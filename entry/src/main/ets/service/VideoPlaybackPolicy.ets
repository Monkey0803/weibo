/** 播放器纯策略：不导入 UI 组件，不访问播放器、窗口或存储。 */
export enum VideoFullscreenPhase {
  INLINE = 0,
  ENTERING = 1,
  ACTIVE = 2,
  EXITING = 3,
  DISPOSED = 4
}

/** 全屏播放器只有在浮层已出现且视频准备完成后才能执行一次进度迁移。 */
export function canActivateFullscreen(phase: VideoFullscreenPhase, coverAppeared: boolean,
  videoPrepared: boolean, transferApplied: boolean): boolean {
  return phase === VideoFullscreenPhase.ENTERING && coverAppeared && videoPrepared && !transferApplied;
}

/** 屏蔽上一轮全屏会话在快速退出或组件销毁后送达的异步回调。 */
export function acceptsFullscreenSession(activeSession: number, callbackSession: number,
  phase: VideoFullscreenPhase): boolean {
  return activeSession === callbackSession && (phase === VideoFullscreenPhase.ENTERING ||
    phase === VideoFullscreenPhase.ACTIVE);
}

/** 退出全屏时以用户在全屏中的最新播放意图为准；仅未完成迁移时沿用进入前状态。 */
export function shouldResumeInlineAfterFullscreen(previousPhase: VideoFullscreenPhase,
  playbackActive: boolean, entryShouldResume: boolean): boolean {
  if (previousPhase === VideoFullscreenPhase.ENTERING) {
    return entryShouldResume;
  }
  return previousPhase === VideoFullscreenPhase.ACTIVE && playbackActive;
}

/** 接口时长可能是数字或数字字符串；非法值返回 0 表示未知。 */
export function normalizeVideoDurationSeconds(value: number | string | undefined): number {
  const numeric: number = typeof value === 'number' ? value : typeof value === 'string' ? Number(value.trim()) : Number.NaN;
  if (!Number.isFinite(numeric) || numeric <= 0) { return 0; }
  return Math.floor(numeric);
}

/** 将秒数格式化为视频控制栏使用的 mm:ss / h:mm:ss。 */
export function formatVideoPlaybackTime(seconds: number): string {
  const safeSeconds: number = Number.isFinite(seconds) && seconds > 0 ? Math.floor(seconds) : 0;
  const hours: number = Math.floor(safeSeconds / 3600);
  const minutes: number = Math.floor((safeSeconds % 3600) / 60);
  const remainingSeconds: number = safeSeconds % 60;
  const minuteText: string = hours > 0 ? minutes.toString().padStart(2, '0') : minutes.toString();
  const secondText: string = remainingSeconds.toString().padStart(2, '0');
  return hours > 0 ? hours.toString() + ':' + minuteText + ':' + secondText : minuteText + ':' + secondText;
}

/** Native Slider also emits End when a bound value is clamped; it is not a seek gesture. */
export function acceptsVideoProgressChange(mode: SliderChangeMode, hasUserInput: boolean, prepared: boolean): boolean {
  return prepared && (mode === SliderChangeMode.Begin || mode === SliderChangeMode.Moving ||
    mode === SliderChangeMode.Click || (mode === SliderChangeMode.End && hasUserInput));
}

/** A drag preview is not a committed playback position until the user releases the slider. */
export function videoProgressCommittedPosition(displayed: number, nativePosition: number, dragging: boolean): number {
  return dragging ? nativePosition : displayed;
}
