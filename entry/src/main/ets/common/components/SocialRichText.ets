import { TextLayoutFrame } from './TextLayoutFrame';
import { common } from '@kit.AbilityKit';
import { ColorMetrics } from '@kit.ArkUI';
import { pasteboard } from '@kit.BasicServicesKit';
import { KeyCode } from '@kit.InputKit';
import { common2D, drawing } from '@kit.ArkGraphics2D';
import { SocialTextEntity } from '../../model/WeiboModels';
import { socialEntityActionService } from '../../service/SocialEntityActionService';
import { socialEntityInteractionGuard } from '../../service/SocialEntityInteractionGuard';
import { SocialRichTextPart, socialRichTextCache } from '../../service/SocialRichTextCache';
import { SocialEmotionCatalog, socialEmotionCatalog } from '../../service/SocialEmotionCatalog';
import { contentActionService } from '../../service/ContentActionService';

@ComponentV2
export struct SocialRichText {
  @Param text: string = '';
  @Param entities: SocialTextEntity[] = [];
  @Param fontSize: Resource = $r('app.float.type_body_size');
  @Param fontColor: ResourceColor = $r('app.color.hm_text_primary');
  @Param lineHeight: Resource = $r('app.float.type_body_line_height');
  @Event onLayoutLength: (length: number) => void = () => {};
  @Param layoutOptions: TextOptions | undefined = undefined;
  @Param maxLines: number = 100000;
  @Param brandColor: ResourceColor = $r('app.color.hm_brand');
  @Param navPathStack: NavPathStack = new NavPathStack();
  @Param emotionsOnly: boolean = false;
  @Param copyPlainText: boolean = false;
  @Param fillWidth: boolean = true;
  @Local emotionCatalog: SocialEmotionCatalog = socialEmotionCatalog;
  @Local failedEmotions: string[] = [];
  @Event onPlainTap: () => void = (): void => {};
  /** 弹层可延迟导航至关闭动画结束；普通调用方仍直接执行。 */
  @Event onNavigate: (action: () => void) => void = (action: () => void): void => action();
  private selectionStart: number = -1;
  private selectionEnd: number = -1;

  private parts(_revision: number): SocialRichTextPart[] {
    return socialRichTextCache.parts(this.text, this.emotionsOnly ? [] : this.entities);
  }

  private mounted: boolean = false;

  private reportLayout(): void {
    if (this.mounted && this.layoutOptions) {
      this.onLayoutLength(socialRichTextCache.layoutLength(this.parts(this.emotionCatalog.revision), this.failedEmotions));
    }
  }

  // 虚拟列表更换正文或表情回退后，预览高度可能不变。
  @Monitor('text', 'entities', 'failedEmotions', 'emotionCatalog.revision', 'maxLines')
  refreshLayout(): void {
    if (this.layoutOptions && this.mounted) {
      this.getUIContext().postFrameCallback(new TextLayoutFrame((): void => this.reportLayout()));
    }
  }

  aboutToDisappear(): void { this.mounted = false; }

  aboutToAppear(): void {
    this.mounted = true;
    this.emotionCatalog.ensureLoaded();
  }

  private copySelection(start: number, end: number): boolean {
    if (start < 0 || end < 0 || start === end) { return false; }
    const selected: string = socialRichTextCache.plainSelection(this.text, start, end, this.failedEmotions);
    if (selected.length === 0) { return false; }
    contentActionService.copy(selected, pasteboard.ShareOption.LOCALDEVICE);
    return true;
  }

  private handleCopyKey(event: KeyEvent): boolean {
    if (!this.copyPlainText || event.type !== KeyType.Down) { return false; }
    const copyShortcut: boolean = (event.keyCode === KeyCode.KEYCODE_C || event.keyCode === KeyCode.KEYCODE_INSERT) &&
      (event.getModifierKeyState?.(['Ctrl']) ?? false);
    if (!copyShortcut && event.keyCode !== KeyCode.KEYCODE_COPY) { return false; }
    this.copySelection(this.selectionStart, this.selectionEnd);
    return true;
  }

  private superTopicIconFilter(): drawing.ColorFilter {
    let tint: ColorMetrics;
    try { tint = ColorMetrics.resourceColor(this.brandColor); }
    catch (error) { tint = ColorMetrics.rgba(128, 128, 128); }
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
    Text(undefined, this.layoutOptions) {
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
    .onSizeChange((): void => this.reportLayout())
    .fontSize(this.fontSize)
    .fontColor(this.fontColor)
    .lineHeight(this.lineHeight)
    .fontWeight(FontWeight.Regular)
    .maxLines(this.maxLines)
    .textOverflow({ overflow: TextOverflow.Ellipsis })
    .width(this.fillWidth ? '100%' : undefined)
    .hitTestBehavior(this.emotionsOnly && !this.copyPlainText ? HitTestMode.None : HitTestMode.Default)
    .copyOption(this.copyPlainText ? CopyOptions.LocalDevice : CopyOptions.None)
    .focusable(this.copyPlainText)
    .focusOnTouch(this.copyPlainText)
    .editMenuOptions({
      onCreateMenu: (items: TextMenuItem[]): TextMenuItem[] => items,
      onMenuItemClick: (item: TextMenuItem, range: TextRange): boolean =>
        this.copyPlainText && item.id.equals(TextMenuItemId.COPY) &&
        this.copySelection(range.start ?? this.selectionStart, range.end ?? this.selectionEnd)
    })
    .onTextSelectionChange((start: number, end: number): void => {
      this.selectionStart = start;
      this.selectionEnd = end;
    })
    .onKeyPreIme((event: KeyEvent): boolean => this.handleCopyKey(event))
    .onTouch((event: TouchEvent): void => {
      if (!this.emotionsOnly && event.type === TouchType.Up) {
        event.stopPropagation();
      }
    })
    .onClick((): void => {
      if (!this.emotionsOnly && !socialEntityInteractionGuard.blocked()) {
        this.onPlainTap();
      }
    })
  }
}
