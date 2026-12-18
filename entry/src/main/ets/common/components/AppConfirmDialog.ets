import { appTypographyMetrics } from '../styles/AppTypographyMetrics';
import { AppTextStyle, AppTextRole } from '../styles/AppVisualStyles';
import { AdaptiveLayoutMetrics } from '../../service/AdaptiveLayoutMetrics';
import { deviceService } from '../../service/DeviceService';

/** 可复用的确认弹窗内容，由调用方通过 PromptAction 放入系统弹窗背板。 */
@ComponentV2
export struct AppConfirmDialog {
  @Param title: ResourceStr = '';
  @Param message: ResourceStr = '';
  @Param cancelLabel: ResourceStr = $r('app.string.action_cancel');
  @Param confirmLabel: ResourceStr = $r('app.string.action_confirm');
  @Event onCancel: () => void = (): void => {};
  @Event onConfirm: () => void = (): void => {};
  @Local actionTaken: boolean = false;

  build() {
    Column({ space: $r('app.float.space_16') }) {
      Text(this.title)
        .attributeModifier(new AppTextStyle(AppTextRole.SECTION))
        .fontWeight(FontWeight.Medium)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .fontColor($r('app.color.hm_text_primary'))
        .width('100%')
      Scroll() {
        Text(this.message)
          .attributeModifier(new AppTextStyle(AppTextRole.BODY))
          .fontColor($r('app.color.hm_text_secondary'))
          .width('100%')
      }
      .width('100%')
      .constraintSize({ maxHeight: appTypographyMetrics.dialogMessageMaxHeight(this.getUIContext(),
        AdaptiveLayoutMetrics.dialogMaxHeight(deviceService.windowHeightVp)) })
      .scrollBar(BarState.Auto)
      .align(Alignment.TopStart)
      Row({ space: $r('app.float.space_12') }) {
        Button(this.cancelLabel).fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
          .type(ButtonType.Normal).borderRadius($r('app.float.radius_control'))
          .padding({ left: $r('app.float.space_16'), right: $r('app.float.space_16'),
            top: $r('app.float.space_8'), bottom: $r('app.float.space_8') })
          .layoutWeight(1)
          .constraintSize({ minHeight: $r('app.float.control_min_height') })
          .onClick(() => {
            if (!this.actionTaken) {
              this.actionTaken = true;
              this.onCancel();
            }
          })
        Button(this.confirmLabel).fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
          .type(ButtonType.Normal).borderRadius($r('app.float.radius_control'))
          .padding({ left: $r('app.float.space_16'), right: $r('app.float.space_16'),
            top: $r('app.float.space_8'), bottom: $r('app.float.space_8') })
          .layoutWeight(1)
          .constraintSize({ minHeight: $r('app.float.control_min_height') })
          .onClick(() => {
            if (!this.actionTaken) {
              this.actionTaken = true;
              this.onConfirm();
            }
          })
      }
      .width('100%')
    }
    .width('100%')
    .constraintSize({
      maxWidth: $r('app.float.dialog_max_width'),
      maxHeight: AdaptiveLayoutMetrics.dialogMaxHeight(deviceService.windowHeightVp)
    })
    .padding($r('app.float.space_20'))
  }
}
