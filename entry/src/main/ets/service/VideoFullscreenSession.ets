import { acceptsFullscreenSession, canActivateFullscreen, shouldResumeInlineAfterFullscreen,
  VideoFullscreenPhase } from './VideoPlaybackPolicy';

/** 全屏交接状态；窗口、原生控制器和定时器仍由播放器组件拥有。 */
@ObservedV2
export class VideoFullscreenSession {
  @Trace phase: VideoFullscreenPhase = VideoFullscreenPhase.INLINE;
  @Trace viewSession: number = 0;
  session: number = 0;
  startTimeSeconds: number = 0;
  shouldResume: boolean = false;
  transferCompleted: boolean = false;
  coverAppeared: boolean = false;
  videoPrepared: boolean = false;
  transferApplied: boolean = false;
  inlineResume: boolean = false;
  private exitFrom: VideoFullscreenPhase = VideoFullscreenPhase.INLINE;

  appear(): void {
    if (this.phase === VideoFullscreenPhase.DISPOSED) { this.phase = VideoFullscreenPhase.INLINE; }
  }

  dispose(): void {
    this.session += 1;
    this.phase = VideoFullscreenPhase.DISPOSED;
  }

  enter(position: number, playing: boolean): void {
    this.session += 1;
    this.viewSession = this.session;
    this.phase = VideoFullscreenPhase.ENTERING;
    this.startTimeSeconds = position;
    this.shouldResume = playing;
    this.transferCompleted = false;
    this.coverAppeared = false;
    this.videoPrepared = false;
    this.transferApplied = false;
  }

  accepts(session: number): boolean {
    return acceptsFullscreenSession(this.session, session, this.phase);
  }

  acceptsFailure(session: number): boolean {
    return session === this.session && (this.phase === VideoFullscreenPhase.ENTERING ||
      this.phase === VideoFullscreenPhase.ACTIVE);
  }

  prepareRetry(session: number, position: number): boolean {
    if (!this.acceptsFailure(session)) { return false; }
    this.phase = VideoFullscreenPhase.ENTERING;
    this.startTimeSeconds = position;
    this.shouldResume = false;
    this.videoPrepared = false;
    this.transferApplied = false;
    return true;
  }

  active(session: number): boolean {
    return session === this.session && this.phase === VideoFullscreenPhase.ACTIVE;
  }

  controlsEnabled(): boolean {
    return this.phase === VideoFullscreenPhase.INLINE || this.phase === VideoFullscreenPhase.ACTIVE;
  }

  activate(session: number): boolean {
    if (!this.accepts(session) || !canActivateFullscreen(this.phase,
      this.coverAppeared, this.videoPrepared, this.transferApplied)) { return false; }
    this.transferApplied = true;
    this.phase = VideoFullscreenPhase.ACTIVE;
    return true;
  }

  beginExit(): boolean {
    if (this.transferCompleted || this.phase === VideoFullscreenPhase.INLINE ||
      this.phase === VideoFullscreenPhase.DISPOSED) { return false; }
    this.exitFrom = this.phase;
    this.transferCompleted = true;
    this.phase = VideoFullscreenPhase.EXITING;
    return true;
  }

  captureExit(position: number, playing: boolean): void {
    this.startTimeSeconds = position;
    this.inlineResume = shouldResumeInlineAfterFullscreen(this.exitFrom, playing, this.shouldResume);
  }

  completeExit(): void {
    this.transferCompleted = false;
    this.coverAppeared = false;
    this.videoPrepared = false;
    this.transferApplied = false;
    this.shouldResume = false;
    this.phase = VideoFullscreenPhase.INLINE;
  }

  takeInlineResume(): boolean {
    if (!this.inlineResume) { return false; }
    this.inlineResume = false;
    return true;
  }
}
