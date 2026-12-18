import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppVisibility, appVisibility } from './AppVisibility';

export interface VideoScreenTarget {
  read(): boolean;
  write(keep: boolean): Promise<void>;
}

/** 每个主窗口独立串行写入。仅撤销本服务开启的常亮，保留窗口原有设置。 */
class ScreenWindow {
  private target: VideoScreenTarget;
  private requested: boolean = false;
  private changed: boolean = false;
  private operation: Promise<void> = Promise.resolve();

  constructor(target: VideoScreenTarget) {
    this.target = target;
  }

  update(keep: boolean): Promise<void> {
    this.requested = keep;
    this.operation = this.operation.then(async (): Promise<void> => {
      const desired = this.requested;
      if (this.changed === desired) { return; }
      for (let attempt = 0; attempt < 2 && this.requested === desired; attempt++) {
        try {
          if (desired && this.target.read()) { return; }
          await this.target.write(desired);
          // 记录实际完成的写入，排队中的操作会重新读取最新意图。
          this.changed = desired;
          return;
        } catch (_) {
          hilog.warn(0, 'VideoScreen', 'Window keep-screen-on update failed');
        }
      }
    });
    return this.operation;
  }
}

/** 播放互斥，只有最近开始播放的实例可以释放当前窗口的常亮。 */
export class VideoKeepScreenOn {
  private visibility: AppVisibility;
  private current?: ScreenWindow;
  private sequence: number = 0;
  private owner: number = 0;

  constructor(visibility: AppVisibility) {
    this.visibility = visibility;
  }

  attach(target: VideoScreenTarget): void {
    if (this.current) { this.detach(); }
    this.current = new ScreenWindow(target);
    this.sync();
  }

  detach(): Promise<void> {
    const previous = this.current;
    this.current = undefined;
    this.owner = 0;
    return previous ? previous.update(false) : Promise.resolve();
  }

  acquire(): number {
    this.owner = ++this.sequence;
    this.sync();
    return this.owner;
  }

  release(owner: number): Promise<void> {
    if (!owner || owner !== this.owner) { return Promise.resolve(); }
    this.owner = 0;
    return this.sync();
  }

  sync(): Promise<void> {
    return this.current ? this.current.update(this.owner !== 0 && this.visibility.foreground) : Promise.resolve();
  }
}

export const videoKeepScreenOn = new VideoKeepScreenOn(appVisibility);
