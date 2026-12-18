import { EmotionTextEditor } from '../common/components/EmotionTextEditor';
import { AppIcon } from '../common/components/AppIcon';
import { AppIconName } from '../common/constants/AppIconName';
import { appTypographyMetrics } from '../common/styles/AppTypographyMetrics';
import { MaterialController } from '../service/MaterialController';
import { ThemeColorController } from '../service/ThemeColorController';
import { appSettings } from '../model/AppSettings';
import { MaterialKind } from '../common/constants/SettingsConstants';

const COMMENT_INPUT_ID: string = 'detail-comment-input';

@ComponentV2
export struct DetailCommentComposer {
  @Param commentText: string = '';
  @Param sending: boolean = false;
  @Param sendEnabled: boolean = false;
  @Event onTextChange: (text: string) => void = (): void => {};
  @Event onSend: () => void = (): void => {};
  @Event onMeasured: (height: number) => void = (): void => {};

  private requestCommentFocus(): void {
    try {
      this.getUIContext().getFocusController().requestFocus(COMMENT_INPUT_ID);
    } catch (_err) {
      // HdsTabs 仍在切换布局时可能暂时找不到输入框，用户下一次点击会再次请求焦点。
    }
  }

  private materialActive(): boolean {
    if (!appSettings.immersiveOn || appSettings.materialType === MaterialKind.NONE ||
      !MaterialController.appMaterialOn()) {
      return false;
    }
    if (appSettings.materialType === MaterialKind.IMMERSIVE) {
      return MaterialController.immersiveSupported();
    }
    return MaterialController.supportedTypes().length > 0;
  }

  build() {
    Row({ space: $r('app.float.space_8') }) {
      Stack({ alignContent: Alignment.End }) {
        EmotionTextEditor({ text: this.commentText, placeholder: $r('app.string.comment_hint'),
          controlId: COMMENT_INPUT_ID, onInputTap: (): void => this.requestCommentFocus(),
          textColor: this.materialActive() ? $r('sys.color.font_primary') : $r('app.color.hm_text_primary'),
          hintColor: this.materialActive() ? $r('sys.color.font_secondary') : $r('app.color.hm_text_secondary'),
          caretTint: ThemeColorController.brand(),
          onChange: (text: string): void => { this.onTextChange(text); } })
          .padding({
            left: $r('app.float.space_12'),
            right: $r('app.float.control_min_height'),
            top: $r('app.float.space_8'),
            bottom: $r('app.float.space_8')
          })
          .constraintSize({
            minHeight: appTypographyMetrics.inputMinHeight(this.getUIContext(), $r('app.float.space_8')),
            maxHeight: $r('app.float.detail_comment_input_max_height')
          })
          .width('100%')
          .backgroundColor(this.materialActive() ? Color.Transparent : $r('app.color.hm_card_background'))
          .borderRadius($r('app.float.radius_media'))
        if (this.commentText.length > 0) {
          Button() {
            AppIcon({ icon: AppIconName.CLOSE_CIRCLE, iconSize: $r('app.float.icon_disclosure_size'), tint: this.materialActive()
                ? $r('sys.color.font_secondary') : $r('app.color.hm_text_secondary') })
          }
          .buttonStyle(ButtonStyleMode.TEXTUAL)
          .width($r('app.float.control_min_height'))
          .constraintSize({ minHeight: $r('app.float.control_min_height') })
          .accessibilityText($r('app.string.action_clear_comment'))
          .onClick(() => this.onTextChange(''))
        }
      }
      .layoutWeight(1)
      Button() {
        if (this.sending) {
          LoadingProgress().width($r('app.float.icon_disclosure_size')).height($r('app.float.icon_disclosure_size'))
        } else {
          AppIcon({ icon: AppIconName.SEND, iconSize: $r('app.float.icon_disclosure_size'), tint: this.sendEnabled
              ? ThemeColorController.brand() : $r('app.color.hm_text_secondary') })
        }
      }
        .buttonStyle(ButtonStyleMode.TEXTUAL)
        .width($r('app.float.control_min_height'))
        .constraintSize({ minHeight: $r('app.float.control_min_height') })
        .enabled(this.sendEnabled)
        .accessibilityText($r('app.string.action_send'))
        .onClick(() => this.onSend())
    }
    .width('100%')
    .padding($r('app.float.space_8'))
    .alignItems(VerticalAlign.Center)
    .borderRadius($r('app.float.radius_media'))
    .onAreaChange((_oldArea: Area, newArea: Area) => {
      const height: number = Number(newArea.height);
      if (height > 0) {
        this.onMeasured(height);
      }
    })
  }
}
