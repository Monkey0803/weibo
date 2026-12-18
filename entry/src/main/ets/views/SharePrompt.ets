import { LengthMetrics } from '@kit.ArkUI';
import { AppTextRole, AppTextStyle } from '../common/styles/AppVisualStyles';
import { shareInbox } from '../service/ShareInbox';
import { ThemeColorController } from '../service/ThemeColorController';

@ComponentV2
export struct SharePrompt {
  @Param editing: boolean = false;
  @Param label: ResourceStr = $r('app.string.share_insert');
  @Event onAccept: () => void = () => {};

  build() {
    Column({ space: $r('app.float.space_8') }) {
      Text(shareInbox.rejected ? $r('app.string.share_invalid') :
        this.editing ? shareInbox.text : $r('app.string.share_pending'))
        .attributeModifier(new AppTextStyle(AppTextRole.BODY))
        .fontColor($r('app.color.hm_text_primary')).maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis })
      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.End, alignItems: ItemAlign.Center,
        space: { main: LengthMetrics.resource($r('app.float.space_12')),
          cross: LengthMetrics.resource($r('app.float.space_8')) } }) {
        Button($r('app.string.action_cancel')).fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
          .constraintSize({ minHeight: $r('app.float.control_min_height'), maxWidth: '100%' }).buttonStyle(ButtonStyleMode.TEXTUAL)
          .fontColor(ThemeColorController.brand()).onClick((): void => shareInbox.clear())
        if (!shareInbox.rejected) {
          Button(this.label).fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
            .constraintSize({ minHeight: $r('app.float.control_min_height'), maxWidth: '100%' })
            .backgroundColor(ThemeColorController.brand()).onClick((): void => this.onAccept())
        }
      }.width('100%')
    }.width('100%').padding($r('app.float.list_card_padding'))
    .backgroundColor($r('app.color.hm_card_background')).borderRadius($r('app.float.radius_content_card'))
  }
}
