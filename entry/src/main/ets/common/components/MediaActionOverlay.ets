import { AppIconName } from '../constants/AppIconName';
import { AppIcon } from './AppIcon';
import { AppTextStyle, AppTextRole } from '../styles/AppVisualStyles';
import { MediaActionController, MediaActionStage } from '../../service/MediaActionService';
import { ThemeColorController } from '../../service/ThemeColorController';

@ComponentV2
export struct MediaActionOverlay {
  @Param controller: MediaActionController = new MediaActionController();
  @Event onCancel: () => void = (): void => {};

  private progressText(): ResourceStr {
    if (this.controller.stage === MediaActionStage.CONNECTING || this.controller.totalBytes <= 0) {
      return $r('app.string.media_connecting');
    }
    return $r('app.string.media_downloading', this.controller.progressPercent());
  }

  build() {
    Column({ space: $r('app.float.space_12') }) {
      LoadingProgress()
        .width($r('app.float.progress_size'))
        .height($r('app.float.progress_size'))
      Text(this.progressText())
        .attributeModifier(new AppTextStyle(AppTextRole.BODY))
        .fontColor($r('sys.color.white'))
      Button() {
        AppIcon({ icon: AppIconName.STOP, iconSize: $r('app.float.icon_primary_size'), tint: ThemeColorController.brand() })
      }
        .width($r('app.float.icon_button_size'))
        .height($r('app.float.icon_button_size'))
        .padding(0)
        .buttonStyle(ButtonStyleMode.TEXTUAL)
        .backgroundColor(Color.Transparent)
        .accessibilityText($r('app.string.action_cancel'))
        .onClick(() => this.onCancel())
      .constraintSize({ minHeight: $r('app.float.control_min_height') })
    }
    .padding($r('app.float.space_16'))
    .backgroundColor($r('app.color.hm_scrim'))
    .borderRadius($r('app.float.radius_content_card'))
  }
}
