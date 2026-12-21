import { PiPWindow } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { media } from '@kit.MediaKit';
import { MediaUrlPolicy } from './MediaUrlPolicy';
import { VideoProgressConstants } from '../common/constants/VideoProgressConstants';

/** A manual handoff from ArkUI Video to a surface owned by this component. */
@ObservedV2
export class VideoPictureSession {
  readonly surface = new XComponentController();
  @Trace mounted: boolean = false;
  private attaching: boolean = false;
  private player?: media.AVPlayer;
  private controller?: PiPWindow.PiPController;
  private revision: number = 0;
  private timer: number = -1;
  private position: number = 0;
  private done?: (seconds: number, failed: boolean) => void;

  static supported(): boolean {
    try { return canIUse('SystemCapability.Window.SessionManager') && PiPWindow.isPiPEnabled(); }
    catch (_) { return false; }
  }

  begin(position: number, done: (seconds: number, failed: boolean) => void): void {
    if (this.mounted) { return; }
    this.position = position;
    this.done = done;
    this.mounted = true;
    this.timer = setTimeout((): void => this.stop(true), VideoProgressConstants.PICTURE_START_MS);
  }

  async attach(context: common.UIAbilityContext, source: string): Promise<void> {
    if (canIUse('SystemCapability.Multimedia.Media.Core')) {
      if (!this.mounted || this.player || this.attaching) { return; }
      this.attaching = true;
      const id = this.revision;
      try {
        const url = MediaUrlPolicy.https(source);
        if (!url || !VideoPictureSession.supported()) { this.stop(true); return; }
        // @SuppressWarnings syscap
        const player = await media.createAVPlayer();
        if (id !== this.revision) { await player.release(); return; }
        this.player = player;
        this.attaching = false;
        player.on('error', (): void => { if (id === this.revision) { this.stop(true); } });
        player.on('timeUpdate', (ms: number): void => {
          if (id === this.revision && player.state === 'playing') { this.position = ms / 1000; }
        });
        player.on('stateChange', (state: string): void => {
          if (id !== this.revision) { return; }
          if (state === 'initialized') {
            this.start(context, player, id).catch((): void => { if (id === this.revision) { this.stop(true); } });
          } else if (state === 'completed') {
            this.position = 0;
            this.stop();
          } else if (state === 'playing' || state === 'paused') {
            try {
              this.controller?.updatePiPControlStatus(PiPWindow.PiPControlType.VIDEO_PLAY_PAUSE,
                state === 'playing' ? PiPWindow.PiPControlStatus.PLAY : PiPWindow.PiPControlStatus.PAUSE);
            } catch (_) {}
          }
        });
        player.url = url;
      } catch (_) { if (id === this.revision) { this.stop(true); } }
    } else {
      throw new Error('Required system capability unavailable for attach');
    }
  }

  private async start(context: common.UIAbilityContext, player: media.AVPlayer, id: number): Promise<void> {
    try {
      player.surfaceId = this.surface.getXComponentSurfaceId();
      await player.prepare();
      if (id !== this.revision) { return; }
      const config: PiPWindow.PiPConfiguration = {
        context: context, componentController: this.surface, templateType: PiPWindow.PiPTemplateType.VIDEO_PLAY,
        contentWidth: Math.max(1, player.width), contentHeight: Math.max(1, player.height)
      };
      const controller = await PiPWindow.create(config);
      if (id !== this.revision) { return; }
      this.controller = controller;
      controller.on('stateChange', (state: PiPWindow.PiPState): void => {
        if (id !== this.revision) { return; }
        if (state === PiPWindow.PiPState.STOPPED || state === PiPWindow.PiPState.ERROR) {
          this.stop(state === PiPWindow.PiPState.ERROR, false);
        }
      });
      controller.on('controlEvent', (event: PiPWindow.ControlEventParam): void => {
        if (id !== this.revision || event.controlType !== PiPWindow.PiPControlType.VIDEO_PLAY_PAUSE) { return; }
        const action = event.status === PiPWindow.PiPControlStatus.PLAY ? player.play() : player.pause();
        action.catch((): void => { if (id === this.revision) { this.stop(true); } });
      });
      if (this.position > 0) { player.seek(Math.floor(this.position * 1000)); }
      await controller.startPiP();
      if (id !== this.revision) { await controller.stopPiP(); return; }
      await player.play();
      if (id === this.revision) { this.cancelTimer(); }
    } catch (error) {
      console.error('VideoPictureSession.start failed');
      throw error as Error;
    }
  }

  private cancelTimer(): void {
    if (this.timer >= 0) { clearTimeout(this.timer); this.timer = -1; }
  }

  stop(failed: boolean = false, close: boolean = true, report: boolean = true): void {
    if (!this.mounted) { return; }
    this.revision++;
    this.attaching = false;
    this.cancelTimer();
    const controller = this.controller;
    this.controller = undefined;
    try {
      controller?.off('controlEvent');
      controller?.off('stateChange');
      if (controller && close) { controller.stopPiP().catch((): void => {}); }
    } catch (_) {}
    const player = this.player;
    this.player = undefined;
    if (player) {
      try { player.release().catch((): void => {}); } catch (_) {}
    }
    this.mounted = false;
    const done = this.done;
    this.done = undefined;
    if (report) { done?.(this.position, failed); }
  }
}
