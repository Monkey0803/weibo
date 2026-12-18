import { SegmentButtonV2Items } from '@kit.ArkUI';
import { AppTextRole, AppTextStyle } from '../common/styles/AppVisualStyles';
import { AppSegmentButton } from '../common/components/AppSegmentButton';

@ComponentV2
export struct CommentOrderHeader {
  @Param count: number = 0;
  @Param basic: boolean = false;
  @Param latest: boolean = false;
  @Event onOrder: (latest: boolean) => void = () => {};
  private orderItems = new SegmentButtonV2Items([
    { text: $r('app.string.comment_default_order') },
    { text: $r('app.string.comment_new_order') }
  ]);

  build() {
    Column({ space: $r('app.float.space_4') }) {
      Row() {
        Text($r('app.string.comments_title'))
          .attributeModifier(new AppTextStyle(AppTextRole.TITLE))
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.hm_text_primary'))
        Blank()
        Text(this.count.toString())
          .attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
          .fontColor($r('app.color.hm_text_secondary'))
      }
      .width('100%')
      AppSegmentButton({ items: this.orderItems, selectedIndex: this.latest ? 1 : 0,
        onSelectedIndexChange: (index: number): void => this.onOrder(index === 1) })
      if (this.basic && !this.latest) {
        Text($r('app.string.comments_basic_sort_notice'))
        .attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
        .fontColor($r('app.color.hm_text_secondary'))
        .width('100%')
      }
    }
    .width('100%')
    .padding({ top: $r('app.float.space_8'), bottom: $r('app.float.space_8') })
  }
}
