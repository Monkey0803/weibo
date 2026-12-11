import { common } from '@kit.AbilityKit';
import { ColorMetrics } from '@kit.ArkUI';
import { common2D, drawing } from '@kit.ArkGraphics2D';
import { SocialTextEntity } from '../../model/WeiboModels';
import { socialEntityActionService } from '../../service/SocialEntityActionService';
import { socialEntityInteractionGuard } from '../../service/SocialEntityInteractionGuard';
import { SocialRichTextPart, socialRichTextCache } from '../../service/SocialRichTextCache';
import { SocialEmotionCatalog, socialEmotionCatalog } from '../../service/SocialEmotionCatalog';

@ComponentV2
export struct SocialRichText {
  @Param text: string = '';
  @Param entities: SocialTextEntity[] = [];
  @Param fontSize: Resource = $r('app.float.type_body_size');
  @Param fontColor: ResourceColor = $r('app.color.hm_text_primary');
  @Param lineHeight: Resource = $r('app.float.type_body_line_height');
  @Param maxLines: number = 100000;
  @Param brandColor: ResourceColor = $r('app.color.hm_brand');
  @Param navPathStack: NavPathStack = new NavPathStack();
  @Local emotionCatalog: SocialEmotionCatalog = socialEmotionCatalog;
  @Local failedEmotions: string[] = [];
  @Event onPlainTap: () => void = (): void => {};
  /** 弹层可延迟导航至关闭动画结束；普通调用方仍直接执行。 */
  @Event onNavigate: (action: () => void) => void = (action: () => void): void => action();

  private parts(_revision: number): SocialRichTextPart[] {
    return socialRichTextCache.parts(this.text, this.entities);
  }

  aboutToAppear(): void {
    this.emotionCatalog.ensureLoaded();
  }

  private superTopicIconFilter(): drawing.ColorFilter {
    const tint: ColorMetrics = ColorMetrics.resourceColor(this.brandColor);
    const color: common2D.Color = { alpha: tint.alpha, red: tint.red, green: tint.green, blue: tint.blue };
    return drawing.ColorFilter.createBlendModeColorFilter(color, drawing.BlendMode.SRC_IN);
  }

  private openEntity(entity: SocialTextEntity): void {
    socialEntityInteractionGuard.blockCurrentClick();
    const hostContext: common.UIAbilityContext =
      this.getUIContext().getHostContext() as common.UIAbilityContext;
    const uiContext: UIContext = this.getUIContext();
    const stack: NavPathStack = this.navPathStack;
    this.onNavigate((): void => {
      socialEntityActionService.open(entity, stack, hostContext, uiContext);
    });
  }

  build() {
    Text() {
      ForEach(this.parts(this.emotionCatalog.revision), (part: SocialRichTextPart) => {
        if (part.imageUrl.length > 0 && !this.failedEmotions.includes(part.imageUrl)) {
          ImageSpan(part.imageUrl)
            .size({ width: this.fontSize, height: this.fontSize })
            .verticalAlign(ImageSpanAlignment.CENTER)
            .objectFit(ImageFit.Contain)
            .onError((): void => {
              if (!this.failedEmotions.includes(part.imageUrl)) {
                this.failedEmotions = this.failedEmotions.concat([part.imageUrl]);
              }
            })
        } else if (part.entity !== undefined) {
          if (part.entity.isSuperTopic) {
            ImageSpan($r('app.media.icon_supertopic'))
              .size({ width: this.fontSize, height: this.fontSize })
              .verticalAlign(ImageSpanAlignment.CENTER)
              .colorFilter(this.superTopicIconFilter())
              .onClick((_event: ClickEvent): void => {
                this.openEntity(part.entity as SocialTextEntity);
              })
          }
          Span(part.text)
            .fontColor(this.brandColor)
            .fontWeight(FontWeight.Medium)
            .onClick((_event: ClickEvent): void => {
              this.openEntity(part.entity as SocialTextEntity);
            })
        } else {
          Span(part.text)
        }
      }, (part: SocialRichTextPart): string => part.key)
    }
    .fontSize(this.fontSize)
    .fontColor(this.fontColor)
    .lineHeight(this.lineHeight)
    .fontWeight(FontWeight.Regular)
    .maxLines(this.maxLines)
    .textOverflow({ overflow: TextOverflow.Ellipsis })
    .width('100%')
    .onTouch((event: TouchEvent): void => {
      if (event.type === TouchType.Up) {
        event.stopPropagation();
      }
    })
    .onClick((): void => {
      if (!socialEntityInteractionGuard.blocked()) {
        this.onPlainTap();
      }
    })
  }
}
