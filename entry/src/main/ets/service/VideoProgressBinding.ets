import { VideoProgressConstants } from '../common/constants/VideoProgressConstants';
import { videoProgress, VideoProgressIdentity, VideoProgressService, VideoProgressStorage } from './VideoProgressService';

export enum VideoProgressBindOutcome {
  STALE = 0,
  UNCHANGED = 1,
  BOUND = 2,
  RELEASED_OWNER = 3
}

export abstract class VideoRestoreScheduler {
  abstract schedule(action: () => void, delayMs: number): number;
  abstract cancel(timer: number): void;
}

class NativeVideoRestoreScheduler extends VideoRestoreScheduler {
  schedule(action: () => void, delayMs: number): number { return setTimeout(action, delayMs); }
  cancel(timer: number): void { clearTimeout(timer); }
}

/** 单个播放器的进度绑定、迟到初始化保护与精确恢复等待；不持有 UI 或原生控制器。 */
export class VideoProgressBinding {
  key: string = '';
  owner: number = 0;
  account: string = '';
  generation: number = 0;
  restoreTarget: number = -1;
  private restoreTimer: number = -1;
  private readonly service: VideoProgressService;
  private readonly scheduler: VideoRestoreScheduler;

  constructor(service: VideoProgressService = videoProgress,
    scheduler: VideoRestoreScheduler = new NativeVideoRestoreScheduler()) {
    this.service = service;
    this.scheduler = scheduler;
  }

  async load(storage: () => VideoProgressStorage, identity: () => VideoProgressIdentity,
    active: () => boolean, onBound: (outcome: VideoProgressBindOutcome) => void): Promise<VideoProgressBindOutcome> {
    const generation: number = ++this.generation;
    await this.service.initialize(storage());
    if (!active() || generation !== this.generation) { return VideoProgressBindOutcome.STALE; }
    this.account = this.service.accountId();
    this.key = this.service.bind(identity());
    if (this.service.ownerMatches(this.owner, this.key)) { return VideoProgressBindOutcome.UNCHANGED; }
    if (this.service.owns(this.owner)) {
      this.service.release(this.owner);
      this.owner = 0;
      onBound(VideoProgressBindOutcome.RELEASED_OWNER);
      return VideoProgressBindOutcome.RELEASED_OWNER;
    }
    onBound(VideoProgressBindOutcome.BOUND);
    return VideoProgressBindOutcome.BOUND;
  }

  save(position: number, duration: number, immediate: boolean): void {
    if (this.restoreTarget < 0 && this.service.owns(this.owner)) {
      this.service.update(this.owner, position, duration);
    }
    if (immediate) { this.service.flush(); }
  }

  seek(target: number, nativePosition: number, applySeek: () => void, onTimeout: () => void): void {
    this.clearRestoreTimer();
    this.restoreTarget = Math.abs(nativePosition - target) < VideoProgressConstants.POSITION_EPSILON_SECONDS ? -1 : target;
    applySeek();
    if (this.restoreTarget < 0) { return; }
    this.restoreTimer = this.scheduler.schedule((): void => {
      this.restoreTimer = -1;
      // 保留等待目标：超时后旧 time=0 也不能反写已存进度。
      if (this.restoreTarget >= 0) { onTimeout(); }
    }, VideoProgressConstants.SEEK_TIMEOUT_MS);
  }

  matchesRestore(position: number): boolean {
    return !(this.restoreTarget < 0 || Math.abs(position - this.restoreTarget) > VideoProgressConstants.SEEK_MATCH_SECONDS);
  }

  completeRestore(): void {
    this.restoreTarget = -1;
    this.clearRestoreTimer();
  }

  clearRestoreTimer(): void {
    if (this.restoreTimer >= 0) {
      this.scheduler.cancel(this.restoreTimer);
      this.restoreTimer = -1;
    }
  }

  release(): void {
    this.service.release(this.owner);
    this.owner = 0;
    this.generation += 1;
    this.completeRestore();
  }
}
