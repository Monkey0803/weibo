import { AppIconName } from '../constants/AppIconName';
import { AppIcon } from './AppIcon';
import { AppTextStyle, AppTextRole } from '../styles/AppVisualStyles';
import { NoticeKind, noticeIconName } from '../../service/NotificationService';
import { ThemeColorController } from '../../service/ThemeColorController';

/** 非模态即时反馈的内容；系统弹窗背板负责沉浸光感。 */
@ComponentV2
export struct AppNoticeBar {
  @Param message: ResourceStr = '';
  @Param kind: NoticeKind = NoticeKind.INFO;
  @Param actionText: ResourceStr | undefined = undefined;
  @Event onAction: () => void = (): void => {};
  @Event onClose: () => void = (): void => {};

  private iconColor(): ResourceColor {
    if (this.kind === NoticeKind.ERROR) {
      return $r('app.color.hm_error');
    }
    return this.kind === NoticeKind.SUCCESS ? ThemeColorController.brand() : $r('app.color.hm_text_primary');
  }

  build() {
    Column({ space: $r('app.float.space_8') }) {
      Row({ space: $r('app.float.space_12') }) {
        Stack({ alignContent: Alignment.Center }) {
          AppIcon({ icon: noticeIconName(this.kind), iconSize: $r('app.float.icon_primary_size'), tint: this.iconColor() })
        }
        .width($r('app.float.icon_button_size'))
        .height($r('app.float.icon_button_size'))
        Text(this.message)
          .attributeModifier(new AppTextStyle(AppTextRole.BODY))
          .fontColor($r('app.color.hm_text_primary'))
          .maxLines(6)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)

        Button() {
          AppIcon({ icon: AppIconName.CLOSE, iconSize: $r('app.float.icon_disclosure_size'), tint: $r('app.color.hm_text_secondary') })
        }
        .width($r('app.float.icon_button_size'))
        .height($r('app.float.icon_button_size'))
        .padding(0)
        .buttonStyle(ButtonStyleMode.TEXTUAL)
        .backgroundColor(Color.Transparent)
        .accessibilityText($r('app.string.action_close'))
        .onClick(() => { this.onClose(); })
        .constraintSize({ minHeight: $r('app.float.control_min_height') })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      if (this.actionText !== undefined) {
        Button(this.actionText).fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
          .type(ButtonType.Normal).borderRadius($r('app.float.radius_control'))
          .padding({ left: $r('app.float.space_16'), right: $r('app.float.space_16'),
            top: $r('app.float.space_8'), bottom: $r('app.float.space_8') })
          .buttonStyle(ButtonStyleMode.TEXTUAL)
          .fontColor(ThemeColorController.brand())
          .width('100%')
          .onClick(() => { this.onAction(); })
        .constraintSize({ minHeight: $r('app.float.control_min_height') })
      }
    }
    .width('100%')
    .constraintSize({
      maxWidth: $r('app.float.notice_max_width')
    })
    .padding($r('app.float.space_12'))
    .alignItems(HorizontalAlign.Start)
  }
}
