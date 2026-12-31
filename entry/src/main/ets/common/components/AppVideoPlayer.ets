import { VideoPlaybackControls } from './VideoPlaybackControls';
import { VideoPictureSession } from '../../service/VideoPictureSession';
import { AppIconButton } from './AppIconButton';
import { AppIconName } from '../constants/AppIconName';
import { AppIcon } from './AppIcon';
import { VideoFullscreenSession } from '../../service/VideoFullscreenSession';
import { VideoProgressBinding, VideoProgressBindOutcome } from '../../service/VideoProgressBinding';
import { acceptsFullscreenSession, acceptsVideoProgressChange,
  formatVideoPlaybackTime, normalizeVideoDurationSeconds, videoProgressCommittedPosition, VideoFullscreenPhase } from '../../service/VideoPlaybackPolicy';
import { MediaUrlPolicy } from '../../service/MediaUrlPolicy';
import { VideoProgressConstants } from '../constants/VideoProgressConstants';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { videoProgress, VideoProgressService, VideoProgressIdentity, VideoProgressRecord, videoProgressKeyLabel } from '../../service/VideoProgressService';
import { VideoProgressPreferencesStorage } from '../../service/VideoProgressPreferencesStorage';
import { AppTextStyle, AppTextRole } from '../styles/AppVisualStyles';
import { common } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { appSettings } from '../../model/AppSettings';
import { VIDEO_PLAYBACK_RATE_OPTIONS } from '../../model/SettingsOptions';
import { contentActionService } from '../../service/ContentActionService';
import { fullscreenSystemBars } from '../../service/FullscreenSystemBarController';
import { videoKeepScreenOn } from '../../service/VideoKeepScreenOn';
import { inlineVideoCoordinator } from '../../service/InlineVideoCoordinator';
import { deviceService } from '../../service/DeviceService';
import {
  mediaActionService,
  MediaActionController,
  MediaActionKind,
  MediaActionResult
} from '../../service/MediaActionService';
import { MaterialController } from '../../service/MaterialController';
import { notificationService } from '../../service/NotificationService';
import { safeArea } from '../../service/SafeAreaController';
import { AppMenu } from './AppMenu';
import { MediaActionOverlay } from './MediaActionOverlay';
import { MenuItemSpec, MenuSpec } from './MenuSpec';
import { videoPlaybackMenuSection } from './VideoPlaybackMenu';

export { acceptsFullscreenSession, canActivateFullscreen, shouldResumeInlineAfterFullscreen,
  formatVideoPlaybackTime, acceptsVideoProgressChange, videoProgressCommittedPosition,
  VideoFullscreenPhase } from '../../service/VideoPlaybackPolicy';

const VIDEO_CONTROLS_HIDE_DELAY_MS: number = 3000;


@ComponentV2
export struct AppVideoPlayer {
  @Param videoUrl: string = '';
  @Param videoId: string = '';
  @Param videoPostId: string = '';
  @Param posterUrl: string = '';
  @Param initialDurationSeconds: number = 0;
  @Param playerHeight: Length = '100%';
  @Param playerRadius: Length = 0;
  @Param coordinateInlinePlayback: boolean = false;
  @Param pauseWhenHidden: boolean = false;

  @Local inlineFailed: boolean = false;
  @Local fullscreenFailed: boolean = false;
  @Local playbackRateOverride: string = '';
  @Local playbackTimeSeconds: number = 0;
  @Local videoDurationSeconds: number = 0;
  @Local playbackActive: boolean = false;
  @Local progressSeeking: boolean = false;
  @Local controlsVisible: boolean = true;
  @Local fullscreenVisible: boolean = false;

  @Local private fullscreenState: VideoFullscreenSession = new VideoFullscreenSession();
  private progressBinding: VideoProgressBinding = new VideoProgressBinding(videoProgress);
  private inlineController: VideoController = new VideoController();
  private fullscreenController: VideoController = new VideoController();
  private mediaActions: MediaActionController = new MediaActionController();
  @Local picture: VideoPictureSession = new VideoPictureSession();
  private controlsTimer: number = -1;
  @Local private landscapeForced: boolean = false;
  @Local private orientationBusy: boolean = false;
  private playbackTransferTimer: number = -1;
  private disposed: boolean = false;
  private previousOrientation: window.Orientation = window.Orientation.UNSPECIFIED;
  private previousOrientationCaptured: boolean = false;
  private orientationRequest: Promise<void> | undefined = undefined;
  private orientationChanged: boolean = false;
  private systemBarsOwner: number = 0;
  private navigationLayoutOwner: number = 0;
  @Local private progressService: VideoProgressService = videoProgress;
  private inlinePrepared: boolean = false;
  private inlineHidden: boolean = false;
  private inlineNativePosition: number = 0;
  private fullscreenNativePosition: number = 0;
  private screenOwner: number = 0;
  private screenTransferTimer: number = -1;
  private startingPlayback: boolean = false;
  private progressInputAt: number = 0;
  private retryPosition: number = -1;
  private retryOwner: number = 0;

  @Monitor('videoUrl')
  private mediaIdentityChanged(): void {
    this.picture.stop(false, true, false);
    hilog.info(0, 'VideoProgress', 'source changed key=%{public}s owner=%{public}d pos=%{public}d',
      videoProgressKeyLabel(this.progressBinding.key), this.progressBinding.owner, this.playbackTimeSeconds);
    this.retryPosition = -1;
    this.inlineFailed = false;
    this.fullscreenFailed = false;
    this.releaseProgress();
    this.progressBinding.key = '';
    this.endPlayback();
    this.inlinePrepared = false;
    this.inlineNativePosition = 0;
    this.fullscreenNativePosition = 0;
    this.playbackTimeSeconds = 0;
    this.videoDurationSeconds = this.initialDurationValue();
    this.loadProgress();
  }

  @Monitor('initialDurationSeconds')
  private initialDurationChanged(): void {
    // 原生准备完成前先用接口时长占位；准备完成后以播放器实际时长为准。
    if (!this.disposed && !this.inlinePrepared && !this.fullscreenVisible) {
      this.videoDurationSeconds = this.initialDurationValue();
    }
  }

  private initialDurationValue(): number {
    return normalizeVideoDurationSeconds(this.initialDurationSeconds);
  }

  @Monitor('videoId', 'videoPostId')
  private mediaMetadataChanged(): void {
    // Detail refresh may enrich identity without recreating the native Video source.
    if (!this.disposed) { this.loadProgress(); }
  }

  @Monitor('progressService.revision')
  private sharedProgressChanged(): void {
    if (this.disposed) { return; }
    if (this.progressBinding.account !== this.progressService.accountId()) {
      this.picture.stop(false, true, false);
      this.retryPosition = -1;
      this.progressBinding.generation += 1;
      this.progressBinding.owner = 0;
      this.progressBinding.key = '';
      this.safePause(this.inlineController);
      this.safePause(this.fullscreenController);
      this.endPlayback();
      this.playbackTimeSeconds = 0;
      this.loadProgress();
    } else if (this.progressBinding.key.length > 0 && !this.progressService.owns(this.progressBinding.owner) && !this.progressSeeking) {
      this.picture.stop(false, true, false);
      const saved: VideoProgressRecord = this.progressService.read(this.progressBinding.key);
      this.playbackTimeSeconds = saved.position;
      if (this.playbackActive) {
        this.safePause(this.activeController());
        this.endPlayback();
      }
    }
  }

  private async loadProgress(): Promise<void> {
    await this.progressBinding.load(
      (): VideoProgressPreferencesStorage => new VideoProgressPreferencesStorage(this.hostContext()),
      (): VideoProgressIdentity => new VideoProgressIdentity(this.videoId, this.videoPostId, this.videoUrl),
      (): boolean => !this.disposed,
      (outcome: VideoProgressBindOutcome): void => {
        if (outcome === VideoProgressBindOutcome.RELEASED_OWNER) {
          this.safePause(this.activeController());
          this.endPlayback();
        }
        this.restoreSharedPosition();
      });
  }

  private restoreSharedPosition(): void {
    if (this.progressBinding.key.length === 0 || this.disposed) { return; }
    const saved: VideoProgressRecord = this.progressService.read(this.progressBinding.key);
    this.playbackTimeSeconds = saved.position;
    if (this.inlinePrepared && this.fullscreenState.phase === VideoFullscreenPhase.INLINE) {
      const target: number = this.progressService.restorePosition(this.progressBinding.key, this.videoDurationSeconds);
      this.seekForRestore(this.inlineController, target);
      if (!saved.completed) { this.playbackTimeSeconds = target; }
    }
  }

  private seekForRestore(controller: VideoController, target: number): void {
    const nativePosition: number = controller === this.inlineController ? this.inlineNativePosition : this.fullscreenNativePosition;
    this.progressBinding.seek(target, nativePosition,
      (): void => this.safeSeek(controller, target, SeekMode.Accurate),
      (): void => {
        if (!this.disposed) {
          this.safePause(this.activeController());
          this.endPlayback();
          this.startingPlayback = false;
          this.showControls();
        }
      });
  }

  private clearRestoreTimer(): void {
    this.progressBinding.clearRestoreTimer();
  }

  private onProgressSeeked(info: PlaybackInfo, fullscreenMode: boolean, session: number = 0): void {
    if (!this.acceptsPlaybackEvent(fullscreenMode, session) || !this.progressBinding.matchesRestore(info.time)) { return; }
    if (fullscreenMode) { this.fullscreenNativePosition = info.time; }
    else { this.inlineNativePosition = info.time; }
    this.progressBinding.completeRestore();
  }

  private saveProgress(immediate: boolean = false): void {
    const nativePosition: number = this.fullscreenVisible ? this.fullscreenNativePosition : this.inlineNativePosition;
    const position: number = videoProgressCommittedPosition(this.playbackTimeSeconds, nativePosition, this.progressSeeking);
    this.progressBinding.save(position, this.videoDurationSeconds, immediate);
  }

  private releaseProgress(): void {
    this.saveProgress(true);
    this.progressBinding.release();
  }


  aboutToAppear(): void {
    this.activatePlayback();
  }

  aboutToReuse(): void {
    this.resetReuseState();
    this.activatePlayback();
  }

  aboutToDisappear(): void {
    this.deactivatePlayback();
  }

  aboutToRecycle(): void {
    this.deactivatePlayback();
  }

  private activatePlayback(): void {
    this.disposed = false;
    this.inlineHidden = false;
    this.progressBinding.key = '';
    this.inlinePrepared = false;
    this.inlineNativePosition = 0;
    this.fullscreenNativePosition = 0;
    this.videoDurationSeconds = this.initialDurationValue();
    this.loadProgress();
    this.fullscreenState.appear();
    if (this.coordinateInlinePlayback) {
      inlineVideoCoordinator.register(this.inlineController);
    }
  }

  private deactivatePlayback(): void {
    this.picture.stop();
    this.retryPosition = -1;
    this.releaseProgress();
    this.disposed = true;
    this.endPlayback();
    this.fullscreenState.dispose();
    this.clearControlsTimer();
    this.clearPlaybackTransferTimer();
    this.mediaActions.cancel();
    this.safeStop(this.inlineController);
    this.safeStop(this.fullscreenController);
    if (this.coordinateInlinePlayback) {
      inlineVideoCoordinator.unregister(this.inlineController);
    }
    this.restoreFullscreenWindow();
  }

  // 非装饰成员在复用时不重置，需显式恢复为初始值；@Local 状态由复用流程重置。
  private resetReuseState(): void {
    this.retryPosition = -1;
    this.retryOwner = 0;
    this.startingPlayback = false;
    this.progressInputAt = 0;
    this.screenOwner = 0;
    this.screenTransferTimer = -1;
    this.previousOrientationCaptured = false;
    this.previousOrientation = window.Orientation.UNSPECIFIED;
    this.orientationChanged = false;
    this.orientationRequest = undefined;
    this.systemBarsOwner = 0;
    this.navigationLayoutOwner = 0;
    this.controlsTimer = -1;
    this.playbackTransferTimer = -1;
  }

  private hostContext(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  private videoPlaybackRate(): string {
    const rateId: string = this.playbackRateOverride.length > 0
      ? this.playbackRateOverride : appSettings.videoPlaybackRate;
    return VIDEO_PLAYBACK_RATE_OPTIONS.normalize(rateId);
  }

  private setVideoPlaybackRate(rateId: string): void {
    this.playbackRateOverride = VIDEO_PLAYBACK_RATE_OPTIONS.normalize(rateId);
    this.showControls();
  }

  private activePlayerFailed(): boolean {
    return this.fullscreenVisible ? this.fullscreenFailed : this.inlineFailed;
  }

  private activeController(): VideoController {
    return this.fullscreenVisible ? this.fullscreenController : this.inlineController;
  }

  private playbackControlsEnabled(): boolean {
    return !this.picture.mounted && this.fullscreenState.controlsEnabled();
  }

  private clearControlsTimer(): void {
    if (this.controlsTimer >= 0) {
      clearTimeout(this.controlsTimer);
      this.controlsTimer = -1;
    }
  }

  private clearPlaybackTransferTimer(): void {
    if (this.playbackTransferTimer >= 0) {
      clearTimeout(this.playbackTransferTimer);
      this.playbackTransferTimer = -1;
    }
  }

  private clearScreenTransfer(): void {
    if (this.screenTransferTimer < 0) { return; }
    clearTimeout(this.screenTransferTimer);
    this.screenTransferTimer = -1;
  }

  // 全屏切换期间保留常亮。新播放器未能启动时不能无限持有。
  private beginScreenTransfer(): void {
    this.clearScreenTransfer();
    if (!this.screenOwner) { return; }
    this.screenTransferTimer = setTimeout((): void => {
      this.screenTransferTimer = -1;
      this.releaseScreen();
    }, VideoProgressConstants.SCREEN_TRANSFER_MS);
  }

  private releaseScreen(): void {
    this.clearScreenTransfer();
    videoKeepScreenOn.release(this.screenOwner);
    this.screenOwner = 0;
  }

  private endPlayback(): void {
    this.playbackActive = false;
    this.releaseScreen();
  }

  private safeStart(controller: VideoController): void {
    try {
      controller.start();
    } catch (_error) {
      this.endPlayback();
    }
  }

  private safePause(controller: VideoController): void {
    try {
      controller.pause();
    } catch (_error) {
    }
  }

  private safeStop(controller: VideoController): void {
    try {
      controller.stop();
    } catch (_error) {
    }
  }

  private safeSeek(controller: VideoController, seconds: number, seekMode: SeekMode | undefined = undefined): void {
    try {
      if (seekMode === undefined) {
        controller.setCurrentTime(seconds);
      } else {
        controller.setCurrentTime(seconds, seekMode);
      }
    } catch (_error) {
    }
  }

  private scheduleControlsHide(): void {
    this.clearControlsTimer();
    if (!this.playbackActive || !this.controlsVisible || this.progressSeeking || this.mediaActions.busy()) {
      return;
    }
    this.controlsTimer = setTimeout((): void => {
      this.controlsVisible = false;
      this.controlsTimer = -1;
    }, VIDEO_CONTROLS_HIDE_DELAY_MS);
  }

  private showControls(): void {
    this.controlsVisible = true;
    this.scheduleControlsHide();
  }

  private holdControls(): void {
    this.controlsVisible = true;
    this.clearControlsTimer();
  }

  private toggleControls(): void {
    if (this.controlsVisible) {
      this.controlsVisible = false;
      this.clearControlsTimer();
      return;
    }
    this.showControls();
  }

  private async togglePlayback(): Promise<void> {
    if (!this.playbackControlsEnabled() || this.startingPlayback || this.retryPosition >= 0) { return; }
    this.showControls();
    if (this.playbackActive) {
      this.safePause(this.activeController());
      this.saveProgress(true);
      return;
    }
    this.startingPlayback = true;
    const generation: number = this.progressBinding.generation;
    await this.progressService.initialize(new VideoProgressPreferencesStorage(this.hostContext()));
    this.startingPlayback = false;
    if (this.disposed || generation !== this.progressBinding.generation || !this.playbackControlsEnabled()) { return; }
    if (!this.inlinePrepared && !this.fullscreenVisible) { return; }
    if (this.claimPlaybackOwnership()) {
      const target: number = this.progressService.restorePosition(this.progressBinding.key, this.videoDurationSeconds);
      this.playbackTimeSeconds = target;
      this.seekForRestore(this.activeController(), target);
    }
    if (this.progressBinding.restoreTarget >= 0) { this.seekForRestore(this.activeController(), this.progressBinding.restoreTarget); }
    this.safeStart(this.activeController());
  }

  private claimPlaybackOwnership(): boolean {
    if (this.progressBinding.key.length === 0) {
      this.progressBinding.account = this.progressService.accountId();
      this.progressBinding.key = this.progressService.bind(new VideoProgressIdentity(this.videoId, this.videoPostId, this.videoUrl));
    }
    // Preserve single-player coordination even when history identity is unavailable.
    if (this.coordinateInlinePlayback) { inlineVideoCoordinator.activate(this.inlineController); }
    if (this.progressBinding.key.length > 0 && !this.progressService.owns(this.progressBinding.owner)) {
      this.progressBinding.owner = this.progressService.begin(this.progressBinding.key);
      return true;
    }
    return false;
  }

  private togglePlaybackFromDoubleTap(): void {
    if (this.videoUrl.length === 0 || this.activePlayerFailed() || this.mediaActions.busy()) {
      return;
    }
    this.togglePlayback();
  }

  private eventMatchesActivePlayer(fullscreenMode: boolean): boolean {
    return !this.disposed && fullscreenMode === this.fullscreenVisible;
  }

  private acceptsPlaybackEvent(fullscreenMode: boolean, session: number): boolean {
    if (!fullscreenMode) {
      return this.eventMatchesActivePlayer(false);
    }
    return this.eventMatchesActivePlayer(true) && this.fullscreenState.phase === VideoFullscreenPhase.ACTIVE &&
      acceptsFullscreenSession(this.fullscreenState.session, session, this.fullscreenState.phase);
  }

  private onPlaybackStarted(fullscreenMode: boolean, session: number = 0): void {
    if (!this.acceptsPlaybackEvent(fullscreenMode, session)) {
      return;
    }
    if (this.progressBinding.key.length > 0 && !this.progressService.owns(this.progressBinding.owner)) {
      this.safePause(this.activeController());
      return;
    }
    if (this.picture.mounted || this.activePlayerFailed() || (!fullscreenMode && this.inlineHidden)) {
      this.safePause(this.activeController());
      this.endPlayback();
      return;
    }
    this.clearScreenTransfer();
    this.screenOwner = videoKeepScreenOn.acquire();
    this.playbackActive = true;
    this.scheduleControlsHide();
  }

  private onPlaybackPaused(fullscreenMode: boolean, session: number = 0): void {
    if (!this.acceptsPlaybackEvent(fullscreenMode, session)) {
      return;
    }
    this.endPlayback();
    this.saveProgress(true);
    this.showControls();
  }

  private onPlaybackFinished(fullscreenMode: boolean, session: number = 0): void {
    hilog.info(0, 'VideoProgress', 'finish key=%{public}s owner=%{public}d full=%{public}s',
      videoProgressKeyLabel(this.progressBinding.key), this.progressBinding.owner, fullscreenMode.toString());
    if (!this.acceptsPlaybackEvent(fullscreenMode, session)) {
      return;
    }
    this.endPlayback();
    this.playbackTimeSeconds = this.videoDurationSeconds;
    this.progressBinding.restoreTarget = -1;
    this.clearRestoreTimer();
    this.progressService.update(this.progressBinding.owner, this.videoDurationSeconds, this.videoDurationSeconds, true);
    this.progressService.release(this.progressBinding.owner);
    this.progressBinding.owner = 0;
    this.showControls();
  }

  private onPrepared(info: PreparedInfo): void {
    hilog.info(0, 'VideoProgress', 'prepared key=%{public}s owner=%{public}d dur=%{public}d saved=%{public}d',
      videoProgressKeyLabel(this.progressBinding.key), this.progressBinding.owner, info.duration, this.progressService.read(this.progressBinding.key).position);
    if (this.disposed) { return; }
    if (info.duration > 0) { this.videoDurationSeconds = info.duration; }
    this.inlinePrepared = true;
    if (!this.progressService.owns(this.progressBinding.owner)) { this.restoreSharedPosition(); }
    this.resumeRetryAfterPrepared(false);
  }

  private onPlaybackUpdate(info: PlaybackInfo, fullscreenMode: boolean, session: number = 0): void {
    if (this.acceptsPlaybackEvent(fullscreenMode, session)) {
      if (fullscreenMode) { this.fullscreenNativePosition = info.time; }
      else { this.inlineNativePosition = info.time; }
      this.onProgressSeeked(info, fullscreenMode, session);
    }
    if (this.acceptsPlaybackEvent(fullscreenMode, session) && !this.progressSeeking &&
      this.progressBinding.restoreTarget < 0 && (this.progressBinding.key.length === 0 || this.progressService.owns(this.progressBinding.owner))) {
      this.playbackTimeSeconds = info.time;
      this.saveProgress();
    }
  }

  private onPlaybackError(fullscreenMode: boolean, session: number = 0): void {
    if (this.eventMatchesActivePlayer(fullscreenMode) &&
      (!fullscreenMode || this.fullscreenState.acceptsFailure(session))) {
      this.retryPosition = -1;
      if (fullscreenMode) { this.fullscreenFailed = true; }
      else { this.inlineFailed = true; }
      this.fullscreenState.shouldResume = false;
      this.endPlayback();
      this.clearPlaybackTransferTimer();
      this.clearRestoreTimer();
      this.holdControls();
      hilog.info(0, 'VideoProgress', 'failed full=%{public}s phase=%{public}d session=%{public}d',
        fullscreenMode.toString(), this.fullscreenState.phase, session);
    }
  }

  private onFullscreenPrepared(info: PreparedInfo, session: number): void {
    if (!acceptsFullscreenSession(this.fullscreenState.session, session, this.fullscreenState.phase)) {
      return;
    }
    if (info.duration > 0) { this.videoDurationSeconds = info.duration; }
    this.fullscreenNativePosition = 0;
    this.fullscreenState.videoPrepared = true;
    this.activateFullscreenIfReady(session);
  }

  private changeProgress(nextTime: number, mode: SliderChangeMode): void {
    const hasUserInput: boolean = this.progressSeeking || Date.now() - this.progressInputAt < VideoProgressConstants.INPUT_WINDOW_MS;
    const prepared: boolean = this.videoDurationSeconds > 0 &&
      (this.fullscreenVisible ? this.fullscreenState.videoPrepared : this.inlinePrepared);
    hilog.info(0, 'VideoProgress', 'slider mode=%{public}d user=%{public}s ready=%{public}s value=%{public}d',
      mode, hasUserInput.toString(), prepared.toString(), nextTime);
    if (!this.playbackControlsEnabled() || !acceptsVideoProgressChange(mode, hasUserInput, prepared)) { return; }
    this.playbackTimeSeconds = nextTime;
    if (mode === SliderChangeMode.Begin || mode === SliderChangeMode.Moving) {
      this.progressSeeking = true;
      this.holdControls();
      return;
    }
    if (!this.progressService.owns(this.progressBinding.owner)) {
      inlineVideoCoordinator.activate(this.inlineController);
      this.progressBinding.owner = this.progressService.begin(this.progressBinding.key);
    }
    this.seekForRestore(this.activeController(), nextTime);
    this.progressService.update(this.progressBinding.owner, nextTime, this.videoDurationSeconds);
    this.progressService.flush();
    this.progressInputAt = 0;
    this.progressSeeking = false;
    this.scheduleControlsHide();
  }

  private async setSensorOrientation(session: number): Promise<void> {
    if (!this.isFullscreenSessionActive(session) || this.orientationRequest !== undefined) {
      return;
    }
    try {
      const mainWindow: window.Window = this.hostContext().windowStage.getMainWindowSync();
      this.previousOrientation = mainWindow.getPreferredOrientation();
      this.previousOrientationCaptured = true;
      const request: Promise<void> = mainWindow
        .setPreferredOrientation(window.Orientation.AUTO_ROTATION_RESTRICTED)
        .then((): void => {
          this.orientationChanged = true;
        })
        .catch((_error: BusinessError): void => {
          this.orientationChanged = false;
          this.previousOrientationCaptured = false;
        });
      this.orientationRequest = request;
      await request;
      if (this.orientationRequest === request) {
        this.orientationRequest = undefined;
      }
      if (!this.isFullscreenSessionActive(session)) {
        await this.restoreOrientation();
      }
    } catch (_error) {
      this.orientationChanged = false;
      this.previousOrientationCaptured = false;
      this.orientationRequest = undefined;
    }
  }

  private async toggleFullscreenOrientation(): Promise<void> {
    const session: number = this.fullscreenState.session;
    if (!this.isFullscreenSessionActive(session) || this.orientationBusy) {
      return;
    }
    this.orientationBusy = true;
    const pendingRequest: Promise<void> | undefined = this.orientationRequest;
    if (pendingRequest !== undefined) {
      await pendingRequest;
      if (this.orientationRequest === pendingRequest) {
        this.orientationRequest = undefined;
      }
    }
    if (!this.isFullscreenSessionActive(session) || this.orientationRequest !== undefined) {
      this.orientationBusy = false;
      return;
    }
    try {
      const mainWindow: window.Window = this.hostContext().windowStage.getMainWindowSync();
      if (!this.previousOrientationCaptured) {
        this.previousOrientation = mainWindow.getPreferredOrientation();
        this.previousOrientationCaptured = true;
      }
      const nextLandscapeForced: boolean = !this.landscapeForced;
      const nextOrientation: window.Orientation = nextLandscapeForced
        ? window.Orientation.LANDSCAPE : window.Orientation.PORTRAIT;
      const request: Promise<void> = mainWindow
        .setPreferredOrientation(nextOrientation)
        .then((): void => {
          this.orientationChanged = true;
          if (this.isFullscreenSessionActive(session)) {
            this.landscapeForced = nextLandscapeForced;
          }
        })
        .catch((_error: BusinessError): void => {
        });
      this.orientationRequest = request;
      await request;
      if (this.orientationRequest === request) {
        this.orientationRequest = undefined;
      }
      this.orientationBusy = false;
      if (!this.isFullscreenSessionActive(session)) {
        await this.restoreOrientation();
      } else {
        this.scheduleControlsHide();
      }
    } catch (_error) {
      this.orientationRequest = undefined;
      this.orientationBusy = false;
      if (this.isFullscreenSessionActive(session)) {
        this.scheduleControlsHide();
      }
    }
  }

  private isFullscreenSessionActive(session: number): boolean {
    return !this.disposed && session === this.fullscreenState.session &&
      this.fullscreenState.phase === VideoFullscreenPhase.ACTIVE;
  }

  private async restoreOrientation(): Promise<void> {
    const pendingRequest: Promise<void> | undefined = this.orientationRequest;
    if (pendingRequest !== undefined) {
      await pendingRequest;
    }
    this.landscapeForced = false;
    this.orientationBusy = false;
    if (!this.previousOrientationCaptured || !this.orientationChanged) {
      return;
    }
    this.orientationChanged = false;
    this.previousOrientationCaptured = false;
    try {
      const mainWindow: window.Window = this.hostContext().windowStage.getMainWindowSync();
      await mainWindow.setPreferredOrientation(this.previousOrientation);
    } catch (_error) {
    }
  }

  private hideSystemBars(session: number): void {
    if (!acceptsFullscreenSession(this.fullscreenState.session, session, this.fullscreenState.phase) || this.disposed ||
      this.systemBarsOwner > 0) {
      return;
    }
    try {
      const mainWindow: window.Window = this.hostContext().windowStage.getMainWindowSync();
      this.systemBarsOwner = fullscreenSystemBars.acquire(mainWindow);
    } catch (_error) {
      this.systemBarsOwner = 0;
    }
  }

  private async restoreSystemBars(): Promise<void> {
    const owner: number = this.systemBarsOwner;
    if (owner <= 0) {
      return;
    }
    this.systemBarsOwner = 0;
    await fullscreenSystemBars.release(owner);
  }

  private async restoreFullscreenWindow(): Promise<void> {
    // 先取走本轮令牌，重复销毁/退出回调不会释放之后的新会话。
    const layoutOwner: number = this.navigationLayoutOwner;
    this.navigationLayoutOwner = 0;
    const systemBarsRestore: Promise<void> = this.restoreSystemBars();
    try {
      await this.restoreOrientation();
      await systemBarsRestore;
      await deviceService.waitForNavigationLayout(layoutOwner);
    } finally {
      deviceService.releaseNavigationLayout(layoutOwner);
    }
  }

  private openFullscreen(): void {
    if (this.picture.mounted) { return; }
    if (this.videoUrl.length === 0 || this.fullscreenState.phase !== VideoFullscreenPhase.INLINE || this.disposed) {
      return;
    }
    this.saveProgress(true);
    this.retryPosition = -1;
    this.navigationLayoutOwner = deviceService.acquireNavigationLayout();
    this.fullscreenFailed = false;
    this.fullscreenState.enter(this.playbackTimeSeconds, this.playbackActive);
    this.beginScreenTransfer();
    this.landscapeForced = false;
    this.orientationBusy = false;
    this.safePause(this.inlineController);
    this.controlsVisible = true;
    this.clearControlsTimer();
    this.clearPlaybackTransferTimer();
    this.fullscreenVisible = true;
  }

  private onFullscreenCoverAppeared(): void {
    const session: number = this.fullscreenState.viewSession;
    if (!acceptsFullscreenSession(this.fullscreenState.session, session, this.fullscreenState.phase)) {
      return;
    }
    this.fullscreenState.coverAppeared = true;
    this.activateFullscreenIfReady(session);
  }

  private onFullscreenCoverWillAppear(): void {
    const session: number = this.fullscreenState.viewSession;
    if (acceptsFullscreenSession(this.fullscreenState.session, session, this.fullscreenState.phase)) {
      this.hideSystemBars(session);
    }
  }

  private activateFullscreenIfReady(session: number): void {
    if (!this.fullscreenState.activate(session)) { return; }
    if (this.retryPosition >= 0) { this.resumeRetryAfterPrepared(true, session); }
    else { this.seekForRestore(this.fullscreenController, this.fullscreenState.startTimeSeconds); }
    if (this.fullscreenState.shouldResume) {
      this.playbackTransferTimer = setTimeout((): void => {
        this.playbackTransferTimer = -1;
        if (!this.disposed && this.fullscreenState.phase === VideoFullscreenPhase.ACTIVE &&
          session === this.fullscreenState.session) {
          this.safeStart(this.fullscreenController);
        }
      }, 0);
    }
    this.setSensorOrientation(session);
  }

  private beginFullscreenExit(): void {
    if (!this.fullscreenState.beginExit()) { return; }
    this.retryPosition = -1;
    this.clearPlaybackTransferTimer();
    this.saveProgress(true);
    this.fullscreenState.captureExit(this.playbackTimeSeconds, this.playbackActive);
    this.beginScreenTransfer();
    this.safePause(this.fullscreenController);
    this.fullscreenVisible = false;
  }

  private async onFullscreenDisappeared(): Promise<void> {
    const session: number = this.fullscreenState.viewSession;
    if (this.fullscreenState.phase !== VideoFullscreenPhase.EXITING) {
      return;
    }
    this.safeStop(this.fullscreenController);
    await this.restoreFullscreenWindow();
    if (this.disposed || session !== this.fullscreenState.session ||
      this.fullscreenState.phase !== VideoFullscreenPhase.EXITING) {
      return;
    }
    this.seekForRestore(this.inlineController, this.fullscreenState.startTimeSeconds);
    this.fullscreenState.completeExit();
    if (this.fullscreenState.takeInlineResume()) {
      if (this.coordinateInlinePlayback) {
        inlineVideoCoordinator.activate(this.inlineController);
      }
      this.playbackTransferTimer = setTimeout((): void => {
        this.playbackTransferTimer = -1;
        if (!this.disposed && this.fullscreenState.phase === VideoFullscreenPhase.INLINE &&
          session === this.fullscreenState.session) {
          this.safeStart(this.inlineController);
        }
      }, 0);
    }
    this.scheduleControlsHide();
  }

  private closeFullscreen(): void {
    this.beginFullscreenExit();
  }

  private notifyMediaResult(result: MediaActionResult, isShare: boolean = false): void {
    if (result.success) {
      if (!isShare) {
        notificationService.showSuccess(this.getUIContext(), $r('app.string.notice_media_saved'));
      }
      return;
    }
    if (result.cancelled) {
      notificationService.showInfo(this.getUIContext(), $r('app.string.notice_media_cancelled'));
      return;
    }
    notificationService.showError(this.getUIContext(), isShare && result.message === 'share'
      ? $r('app.string.notice_share_failed') : $r('app.string.notice_media_failed'));
  }

  private async saveVideo(): Promise<void> {
    this.holdControls();
    this.notifyMediaResult(await mediaActionService.save(this.hostContext(), this.mediaActions,
      this.videoUrl, MediaActionKind.VIDEO));
    this.scheduleControlsHide();
  }

  private async shareVideo(): Promise<void> {
    this.holdControls();
    this.notifyMediaResult(await mediaActionService.share(this.hostContext(), this.mediaActions,
      this.videoUrl, MediaActionKind.VIDEO), true);
    this.scheduleControlsHide();
  }

  private async copyVideoLink(): Promise<void> {
    const success: boolean = await contentActionService.copy(this.videoUrl);
    if (success) {
      notificationService.showSuccess(this.getUIContext(), $r('app.string.notice_copied'));
    } else {
      notificationService.showError(this.getUIContext(), $r('app.string.notice_copy_failed'));
    }
    this.scheduleControlsHide();
  }

  private async openVideoLink(): Promise<void> {
    if (!await contentActionService.openLink(this.hostContext(), this.videoUrl)) {
      notificationService.showError(this.getUIContext(), $r('app.string.notice_open_failed'));
    }
    this.scheduleControlsHide();
  }

  private resumeRetryAfterPrepared(fullscreenMode: boolean, session: number = 0): void {
    if (this.retryPosition < 0 || !this.acceptsPlaybackEvent(fullscreenMode, session)) { return; }
    const position: number = this.retryPosition;
    this.retryPosition = -1;
    if (this.retryOwner !== this.progressBinding.owner || !this.progressService.owns(this.retryOwner)) { return; }
    this.seekForRestore(this.activeController(), position);
    this.safeStart(this.activeController());
  }

  private async retryPlayback(): Promise<void> {
    const fullscreenMode: boolean = this.fullscreenVisible;
    const session: number = this.fullscreenState.session;
    const generation: number = this.progressBinding.generation;
    if (this.disposed || !this.activePlayerFailed() || this.startingPlayback ||
      (fullscreenMode ? !this.fullscreenState.acceptsFailure(session) : !this.playbackControlsEnabled())) { return; }
    this.startingPlayback = true;
    await this.progressService.initialize(new VideoProgressPreferencesStorage(this.hostContext()));
    this.startingPlayback = false;
    if (this.disposed || generation !== this.progressBinding.generation || !this.activePlayerFailed() ||
      fullscreenMode !== this.fullscreenVisible || session !== this.fullscreenState.session ||
      (fullscreenMode ? !this.fullscreenState.acceptsFailure(session) : !this.playbackControlsEnabled())) { return; }
    this.saveProgress(true);
    this.claimPlaybackOwnership();
    this.retryPosition = this.playbackTimeSeconds;
    this.retryOwner = this.progressBinding.owner;
    this.endPlayback();
    this.clearPlaybackTransferTimer();
    this.clearRestoreTimer();
    this.progressBinding.restoreTarget = this.retryPosition;
    this.holdControls();
    if (fullscreenMode) { this.fullscreenFailed = false; }
    else { this.inlineFailed = false; }
    if (fullscreenMode) {
      this.fullscreenNativePosition = 0;
      this.fullscreenState.prepareRetry(session, this.retryPosition);
    } else {
      this.inlinePrepared = false;
      this.inlineNativePosition = 0;
    }
    hilog.info(0, 'VideoProgress', 'retry full=%{public}s pos=%{public}d session=%{public}d',
      fullscreenMode.toString(), this.retryPosition, session);
    try { this.activeController().reset(); } catch (_error) { this.onPlaybackError(fullscreenMode, session); }
  }

  private startPicture(): void {
    if (!this.playbackActive || this.disposed || this.fullscreenVisible || !this.playbackControlsEnabled() ||
      this.fullscreenState.phase !== VideoFullscreenPhase.INLINE || !VideoPictureSession.supported()) { return; }
    this.saveProgress(true);
    this.safePause(this.inlineController);
    this.endPlayback();
    this.picture.begin(this.playbackTimeSeconds, (seconds: number, failed: boolean): void => {
      if (this.disposed) { return; }
      this.inlineNativePosition = seconds;
      this.playbackTimeSeconds = seconds;
      this.safeSeek(this.inlineController, seconds);
      this.saveProgress(true);
      this.showControls();
      if (failed) { notificationService.showError(this.getUIContext(), $r('app.string.picture_failed')); }
    });
  }

  private videoMenuSpec(): MenuSpec {
    const available: boolean = this.videoUrl.length > 0 && !this.mediaActions.busy();
    return MenuSpec.fromItems([
      new MenuItemSpec('picture', $r('app.string.picture_start'), () => this.startPicture()).withIcon(AppIconName.MINIMIZE)
        .withEnabled(available && !this.fullscreenVisible && this.playbackActive && VideoPictureSession.supported()),
      new MenuItemSpec('save-video', $r('app.string.action_save_video'), () => this.saveVideo()).withIcon(AppIconName.DOWNLOAD)
        .withEnabled(available),
      new MenuItemSpec('share-video', $r('app.string.action_share_video'), () => this.shareVideo()).withIcon(AppIconName.SHARE)
        .withEnabled(available),
      new MenuItemSpec('copy-video-link', $r('app.string.action_copy_link'), () => this.copyVideoLink()).withIcon(AppIconName.COPY_LINK)
        .withEnabled(available),
      new MenuItemSpec('open-video-link', $r('app.string.action_open_browser'), () => this.openVideoLink()).withIcon(AppIconName.OPEN_BROWSER)
        .withEnabled(available)
    ]);
  }

  private videoSpeedMenuSpec(): MenuSpec {
    return MenuSpec.fromSections([
      videoPlaybackMenuSection(this.videoPlaybackRate(), (rateId: string) => this.setVideoPlaybackRate(rateId))
    ]);
  }

  @Builder
  VideoMenu() {
    AppMenu(this.videoMenuSpec());
  }

  @Builder
  VideoSpeedMenu() {
    AppMenu(this.videoSpeedMenuSpec());
  }

  @Builder
  TopControls() {
    Row({ space: $r('app.float.space_4') }) {
      Blank()
      Button() {
        Text(VIDEO_PLAYBACK_RATE_OPTIONS.labelOf(this.videoPlaybackRate()))
          .attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
          .fontWeight(FontWeight.Medium)
          .fontColor($r('sys.color.white'))
      }
      .constraintSize({ minWidth: $r('app.float.video_speed_control_width'),
        minHeight: $r('app.float.icon_button_size') })
      .buttonStyle(ButtonStyleMode.TEXTUAL)
      .backgroundColor(Color.Transparent)
      .accessibilityText($r('app.string.menu_video_speed'))
      .onClick(() => this.holdControls())
      .bindMenu(this.VideoSpeedMenu(), MaterialController.menuOptions(appSettings.immersiveOn))
      .constraintSize({ minHeight: $r('app.float.control_min_height') })
      Button() {
        AppIcon({ icon: AppIconName.MORE, iconSize: $r('app.float.icon_disclosure_size'), tint: $r('sys.color.white') })
      }
      .width($r('app.float.icon_button_size'))
      .height($r('app.float.icon_button_size'))
      .buttonStyle(ButtonStyleMode.TEXTUAL)
      .backgroundColor(Color.Transparent)
      .accessibilityText($r('app.string.action_more'))
      .onClick(() => this.holdControls())
      .bindMenu(this.VideoMenu(), MaterialController.menuOptions(appSettings.immersiveOn))
      .constraintSize({ minHeight: $r('app.float.control_min_height') })
    }
    .width('100%')
    .padding({ left: $r('app.float.space_8'), right: $r('app.float.space_8') })
    .linearGradient({
      angle: 180,
      colors: [[$r('app.color.hm_preview_control'), 0.0], [Color.Transparent, 1.0]]
    })
  }

  @Builder
  ControlsOverlay(fullscreenMode: boolean) {
    Column() {
      this.TopControls()
      Blank()
      VideoPlaybackControls({
        fullscreenMode: fullscreenMode,
        playbackActive: this.playbackActive,
        controlsEnabled: this.playbackControlsEnabled(),
        playbackTimeSeconds: this.playbackTimeSeconds,
        videoDurationSeconds: this.videoDurationSeconds,
        orientationBusy: this.orientationBusy,
        landscapeForced: this.landscapeForced,
        onPlayToggle: (): void => { this.togglePlayback(); },
        onSeekInput: (): void => { this.progressInputAt = Date.now(); },
        onSeekCancel: (): void => {
          this.playbackTimeSeconds = videoProgressCommittedPosition(this.playbackTimeSeconds,
            fullscreenMode ? this.fullscreenNativePosition : this.inlineNativePosition, this.progressSeeking);
          this.progressInputAt = 0;
          this.progressSeeking = false;
        },
        onSeek: (time: number, mode: SliderChangeMode): void => this.changeProgress(time, mode),
        onRotate: (): void => {
          this.holdControls();
          this.toggleFullscreenOrientation();
        },
        onFullscreenToggle: (): void => {
          if (fullscreenMode) { this.closeFullscreen(); } else { this.openFullscreen(); }
        }
      })
    }
    .width('100%')
    .height('100%')
    .padding({
      top: fullscreenMode ? safeArea.videoTopInsetVp : 0,
      bottom: fullscreenMode ? safeArea.videoBottomInsetVp : 0,
      left: fullscreenMode ? safeArea.videoLeftInsetVp : 0,
      right: fullscreenMode ? safeArea.videoRightInsetVp : 0
    })
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Up) {
        event.stopPropagation();
      }
    })
  }

  @Builder
  PlaybackError() {
    Column({ space: $r('app.float.space_8') }) {
      AppIcon({ icon: AppIconName.WARNING, iconSize: $r('app.float.icon_primary_size'), tint: $r('sys.color.white') })
      Text($r('app.string.video_error'))
        .attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
        .fontColor($r('sys.color.white'))
        .textAlign(TextAlign.Center)
      Row({ space: $r('app.float.space_8') }) {
        AppIconButton({ icon: AppIconName.REFRESH, label: $r('app.string.action_retry'), tint: $r('sys.color.white'),
          onTap: (): void => { this.retryPlayback(); } })
        AppIconButton({ icon: AppIconName.OPEN_BROWSER, label: $r('app.string.action_open_browser'), tint: $r('sys.color.white'), controlId: 'video_error_open_browser',
          onTap: (): void => { this.openVideoLink(); } })
      }
    }
    .padding($r('app.float.space_12'))
    .backgroundColor($r('app.color.hm_scrim'))
    .borderRadius($r('app.float.radius_media'))
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Up) {
        event.stopPropagation();
      }
    })
  }

  @Builder
  FullscreenContent(session: number) {
    Stack({ alignContent: Alignment.Center }) {
      Video({
        src: MediaUrlPolicy.https(this.videoUrl),
        previewUri: this.posterUrl,
        controller: this.fullscreenController,
        currentProgressRate: this.videoPlaybackRate()
      })
        .width('100%')
        .height('100%')
        .autoPlay(false)
        .controls(false)
        .objectFit(ImageFit.Contain)
        .backgroundColor($r('app.color.hm_video_background'))
        .onPrepared((info: PreparedInfo) => this.onFullscreenPrepared(info, session))
        .onStart(() => this.onPlaybackStarted(true, session))
        .onPause(() => this.onPlaybackPaused(true, session))
        .onFinish(() => this.onPlaybackFinished(true, session))
        .onUpdate((info: PlaybackInfo) => this.onPlaybackUpdate(info, true, session))
        .onSeeked((info: PlaybackInfo) => this.onProgressSeeked(info, true, session))
        .onError(() => this.onPlaybackError(true, session))
      if (this.controlsVisible) {
        this.ControlsOverlay(true)
      }
      if (this.fullscreenFailed) {
        this.PlaybackError()
      }
      if (this.mediaActions.busy()) {
        MediaActionOverlay({
          controller: this.mediaActions,
          onCancel: () => this.mediaActions.cancel()
        })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.hm_video_background'))
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .gesture(
      GestureGroup(GestureMode.Exclusive,
        TapGesture({ count: 2 })
          .onAction((_event: GestureEvent) => this.togglePlaybackFromDoubleTap()),
        TapGesture({ count: 1 })
          .onAction((_event: GestureEvent) => this.toggleControls())
      )
    )
  }

  @Builder
  FullscreenCover() {
    this.FullscreenContent(this.fullscreenState.viewSession)
  }

  @Builder
  DurationBadge() {
    Row() {
      Text(formatVideoPlaybackTime(this.videoDurationSeconds))
        .attributeModifier(new AppTextStyle(AppTextRole.METADATA))
        .fontColor($r('sys.color.white'))
        .fontFeature('tnum')
    }
    .padding({
      left: $r('app.float.space_6'),
      right: $r('app.float.space_6'),
      top: $r('app.float.space_2'),
      bottom: $r('app.float.space_2')
    })
    .backgroundColor($r('app.color.hm_scrim'))
    .borderRadius($r('app.float.radius_tag'))
    .hitTestBehavior(HitTestMode.None)
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Video({
        src: MediaUrlPolicy.https(this.videoUrl),
        previewUri: this.posterUrl,
        controller: this.inlineController,
        currentProgressRate: this.videoPlaybackRate()
      })
        .width('100%')
        .height('100%')
        .autoPlay(false)
        .controls(false)
        .objectFit(ImageFit.Contain)
        .backgroundColor($r('app.color.hm_video_background'))
        .onPrepared((info: PreparedInfo) => this.onPrepared(info))
        .onStart(() => this.onPlaybackStarted(false))
        .onPause(() => this.onPlaybackPaused(false))
        .onFinish(() => this.onPlaybackFinished(false))
        .onUpdate((info: PlaybackInfo) => this.onPlaybackUpdate(info, false))
        .onSeeked((info: PlaybackInfo) => this.onProgressSeeked(info, false))
        .onError(() => this.onPlaybackError(false))
      if (this.picture.mounted) {
        XComponent({ id: 'weilan-picture', type: XComponentType.SURFACE, controller: this.picture.surface })
          .width('100%').height('100%')
          .onLoad((): void => { this.picture.attach(this.hostContext(), this.videoUrl); })
        Button($r('app.string.picture_exit')).onClick((): void => this.picture.stop())
      }
      if (this.controlsVisible && !this.picture.mounted) {
        this.ControlsOverlay(false)
      }
      if (this.videoDurationSeconds > 0 && !this.controlsVisible && !this.picture.mounted && !this.inlineFailed) {
        Row() {
          this.DurationBadge()
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.End)
        .alignItems(VerticalAlign.Bottom)
        .padding($r('app.float.space_8'))
        .hitTestBehavior(HitTestMode.None)
      }
      if (this.inlineFailed) {
        this.PlaybackError()
      }
      if (this.mediaActions.busy()) {
        MediaActionOverlay({
          controller: this.mediaActions,
          onCancel: () => this.mediaActions.cancel()
        })
      }
    }
    .width('100%')
    .height(this.playerHeight)
    .clip(true)
    .borderRadius(this.playerRadius)
    .backgroundColor($r('app.color.hm_video_background'))
    .gesture(
      GestureGroup(GestureMode.Exclusive,
        TapGesture({ count: 2 })
          .onAction((_event: GestureEvent) => this.togglePlaybackFromDoubleTap()),
        TapGesture({ count: 1 })
          .onAction((_event: GestureEvent) => this.toggleControls())
      )
    )
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Up) {
        event.stopPropagation();
      }
    })
    .onVisibleAreaChange([0.0, 0.25], (isVisible: boolean, currentRatio: number) => {
      if (!this.disposed && this.fullscreenState.phase === VideoFullscreenPhase.INLINE) {
        this.inlineHidden = this.pauseWhenHidden && (!isVisible || currentRatio < 0.25);
        if (isVisible && currentRatio >= 0.25 && !this.playbackActive) {
          this.restoreSharedPosition();
        } else if (this.inlineHidden) {
          this.retryPosition = -1;
          this.saveProgress(true);
          this.safePause(this.inlineController);
          this.endPlayback();
        }
      }
    })
    .bindContextMenu(this.VideoMenu(), ResponseType.LongPress)
    .bindContentCover($$this.fullscreenVisible, this.FullscreenCover, {
      modalTransition: ModalTransition.ALPHA,
      backgroundColor: $r('app.color.hm_video_background'),
      enableSafeArea: false,
      onWillAppear: () => this.onFullscreenCoverWillAppear(),
      onAppear: () => this.onFullscreenCoverAppeared(),
      onWillDisappear: () => this.beginFullscreenExit(),
      onDisappear: () => this.onFullscreenDisappeared()
    })
  }
}
