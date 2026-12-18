import { appTypographyMetrics } from '../styles/AppTypographyMetrics';
import { AppIconName } from '../constants/AppIconName';
import { AppIcon } from './AppIcon';
import { formatVideoPlaybackTime } from '../../service/VideoPlaybackPolicy';
import { KeyCode } from '@kit.InputKit';
import { AppTextStyle, AppTextRole } from '../styles/AppVisualStyles';

const VIDEO_SEEK_STEP_SECONDS: number = 0.1;

@ComponentV2
export struct VideoPlaybackControls {
  @Param fullscreenMode: boolean = false;
  @Param playbackActive: boolean = false;
  @Param controlsEnabled: boolean = false;
  @Param playbackTimeSeconds: number = 0;
  @Param videoDurationSeconds: number = 0;
  @Param orientationBusy: boolean = false;
  @Param landscapeForced: boolean = false;
  @Event onPlayToggle: () => void = (): void => {};
  @Event onSeekInput: () => void = (): void => {};
  @Event onSeekCancel: () => void = (): void => {};
  @Event onSeek: (time: number, mode: SliderChangeMode) => void = (): void => {};
  @Event onRotate: () => void = (): void => {};
  @Event onFullscreenToggle: () => void = (): void => {};

  private sliderMaximum(): number {
    return Math.max(VIDEO_SEEK_STEP_SECONDS, this.videoDurationSeconds);
  }

  private stackTimes(): boolean {
    return appTypographyMetrics.fontScale > 1 && (this.fullscreenMode || this.videoDurationSeconds >= 3600);
  }

  @Builder
  timeLabel(seconds: number) {
    Text(formatVideoPlaybackTime(seconds))
      .attributeModifier(new AppTextStyle(AppTextRole.METADATA))
      .fontColor($r('sys.color.white'))
      .fontFeature('tnum')
  }

  build() {
    Row({ space: $r('app.float.space_4') }) {
      Button() {
        if (this.playbackActive) {
          AppIcon({ icon: AppIconName.PAUSE, iconSize: $r('app.float.icon_primary_size'), tint: $r('sys.color.white') })
        } else {
          AppIcon({ icon: AppIconName.PLAY, iconSize: $r('app.float.icon_primary_size'), tint: $r('sys.color.white') })
        }
      }
      .width($r('app.float.icon_button_size'))
      .height($r('app.float.icon_button_size'))
      .padding(0)
      .buttonStyle(ButtonStyleMode.TEXTUAL)
      .backgroundColor(Color.Transparent)
      .enabled(this.controlsEnabled)
      .accessibilityText(this.playbackActive
        ? $r('app.string.action_pause_video') : $r('app.string.action_play_video'))
      .onClick(() => this.onPlayToggle())
      .constraintSize({ minHeight: $r('app.float.control_min_height') })
      if (this.stackTimes()) {
        Column() {
          this.timeLabel(this.playbackTimeSeconds)
          this.timeLabel(this.videoDurationSeconds)
        }
      } else {
        this.timeLabel(this.playbackTimeSeconds)
      }
      Slider({
        value: this.playbackTimeSeconds,
        min: 0,
        max: this.sliderMaximum(),
        step: VIDEO_SEEK_STEP_SECONDS,
        style: SliderStyle.InSet
      })
        .enabled(this.controlsEnabled)
        .selectedColor($r('sys.color.white'))
        .trackColor($r('app.color.hm_preview_control'))
        .blockColor($r('sys.color.white'))
        .trackThickness($r('app.float.video_progress_track_height'))
        .blockSize({
          width: $r('app.float.video_progress_thumb_size'),
          height: $r('app.float.video_progress_thumb_size')
        })
        .layoutWeight(1)
        .onTouch((event: TouchEvent) => {
          if (event.type === TouchType.Down) { this.onSeekInput(); }
          else if (event.type === TouchType.Cancel) {
            this.onSeekCancel();
          }
        })
        .onKeyEvent((event: KeyEvent): boolean => {
          if (event.type === KeyType.Down && (event.keyCode === KeyCode.KEYCODE_DPAD_LEFT ||
            event.keyCode === KeyCode.KEYCODE_DPAD_RIGHT || event.keyCode === KeyCode.KEYCODE_MOVE_HOME ||
            event.keyCode === KeyCode.KEYCODE_MOVE_END)) { this.onSeekInput(); }
          return false;
        })
        .onChange((nextTime: number, mode: SliderChangeMode) => this.onSeek(nextTime, mode))
      if (!this.stackTimes()) {
        this.timeLabel(this.videoDurationSeconds)
      }
      if (this.fullscreenMode) {
        Button() {
          AppIcon({ icon: AppIconName.REFRESH, iconSize: $r('app.float.icon_primary_size'), tint: $r('sys.color.white') })
        }
        .width($r('app.float.icon_button_size'))
        .height($r('app.float.icon_button_size'))
        .padding(0)
        .buttonStyle(ButtonStyleMode.TEXTUAL)
        .backgroundColor(Color.Transparent)
        .enabled(this.controlsEnabled && !this.orientationBusy)
        .accessibilityText(this.landscapeForced
          ? $r('app.string.action_force_portrait') : $r('app.string.action_force_landscape'))
        .onClick(() => this.onRotate())
        .constraintSize({ minHeight: $r('app.float.control_min_height') })
      }
      Button() {
        if (this.fullscreenMode) {
          AppIcon({ icon: AppIconName.MINIMIZE, iconSize: $r('app.float.icon_primary_size'), tint: $r('sys.color.white') })
        } else {
          AppIcon({ icon: AppIconName.MAXIMIZE, iconSize: $r('app.float.icon_primary_size'), tint: $r('sys.color.white') })
        }
      }
      .width($r('app.float.icon_button_size'))
      .height($r('app.float.icon_button_size'))
      .padding(0)
      .buttonStyle(ButtonStyleMode.TEXTUAL)
      .backgroundColor(Color.Transparent)
      .accessibilityText(this.fullscreenMode
        ? $r('app.string.action_exit_fullscreen') : $r('app.string.action_enter_fullscreen'))
      .onClick(() => this.onFullscreenToggle())
      .constraintSize({ minHeight: $r('app.float.control_min_height') })
    }
    .width('100%')
    .padding({
      left: $r('app.float.space_8'),
      right: $r('app.float.space_8')
    })
    .linearGradient({
      angle: 0,
      colors: [[$r('app.color.hm_preview_control'), 0.0], [Color.Transparent, 1.0]]
    })
  }
}
