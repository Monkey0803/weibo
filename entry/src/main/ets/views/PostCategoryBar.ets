import { SegmentButtonV2Items } from '@kit.ArkUI';
import { AppSegmentButton } from '../common/components/AppSegmentButton';
import { AppTextRole, AppTextStyle } from '../common/styles/AppVisualStyles';
import { PostCategory } from '../service/PostFilter';

@ComponentV2
export struct PostCategoryBar {
  @Param selected: PostCategory = PostCategory.ALL;
  @Param empty: boolean = false;
  @Param more: boolean = false;
  @Event onSelect: (category: PostCategory) => void = () => {};
  @Event onMore: () => void = () => {};
  private choices = new SegmentButtonV2Items([
    { text: $r('app.string.filter_all') }, { text: $r('app.string.filter_images') },
    { text: $r('app.string.filter_videos') }
  ]);

  build() {
    Column({ space: $r('app.float.space_8') }) {
      AppSegmentButton({ items: this.choices, selectedIndex: this.selected,
        onSelectedIndexChange: (index: number): void => this.onSelect(index) })
      if (this.empty) {
        Text($r('app.string.filter_empty')).attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
          .fontColor($r('app.color.hm_text_secondary'))
        if (this.more) {
          Button($r('app.string.reading_more')).onClick((): void => this.onMore())
        }
      }
    }.width('100%')
  }
}
