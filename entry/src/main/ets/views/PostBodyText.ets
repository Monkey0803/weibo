import { SocialRichText } from '../common/components/SocialRichText';
import { WeiboPost } from '../model/WeiboModels';
import { ThemeColorController } from '../service/ThemeColorController';
import { readingStore } from '../service/ReadingStore';

@ComponentV2
export struct PostBodyText {
  @Param post: WeiboPost = new WeiboPost();
  @Param expanded: boolean = false;
  @Param navPathStack: NavPathStack = new NavPathStack();
  @Event onOpen: () => void = () => {};

  private layout: TextOptions = { controller: new TextController() };
  private readonly previewLines: number = 4;
  @Local unfolded: boolean = false;
  @Local clipped: boolean = false;

  @Monitor('post')
  resetPreview(): void {
    this.unfolded = false;
  }

  private checkPreview(length: number): void {
    if (this.expanded || this.unfolded || this.post.isLongText) { return; }
    try {
      const manager = this.layout.controller.getLayoutManager();
      const lines = manager.getLineCount();
      this.clipped = lines >= this.previewLines &&
        manager.getLineMetrics(this.previewLines - 1).endIndex < length;
    } catch (_) {
      this.clipped = this.post.text.length > 120;
    }
  }

  build() {
    Column({ space: $r('app.float.space_4') }) {
      SocialRichText({
        text: this.post.text, entities: this.post.textEntities,
        layoutOptions: this.expanded ? undefined : this.layout,
        onLayoutLength: (length: number): void => this.checkPreview(length),
        maxLines: this.expanded || this.unfolded ? 100000 : this.previewLines,
        fontSize: readingStore.data.large ? $r('app.float.type_section_size') : $r('app.float.type_body_size'),
        lineHeight: readingStore.data.large ? $r('app.float.type_section_line_height') : $r('app.float.type_body_line_height'),
        brandColor: ThemeColorController.brand(), navPathStack: this.navPathStack,
        onPlainTap: (): void => this.onOpen()
      })
      if (!this.expanded && (this.post.isLongText || this.clipped || this.unfolded)) {
        Button(this.post.isLongText ? $r('app.string.post_read_more') :
          (this.unfolded ? $r('app.string.reading_fold') : $r('app.string.post_expand')))
          .buttonStyle(ButtonStyleMode.TEXTUAL)
          .fontSize($r('app.float.type_secondary_size'))
          .fontColor(ThemeColorController.brand())
          .padding(0)
          .constraintSize({ minHeight: $r('app.float.control_min_height'), minWidth: $r('app.float.control_min_height') })
          .onTouch((event: TouchEvent): void => {
            if (event.type === TouchType.Up) { event.stopPropagation(); }
          })
          .onClick((): void => {
            if (this.post.isLongText) { this.onOpen(); }
            else { this.unfolded = !this.unfolded; }
          })
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}
