import { appSettings } from '../model/AppSettings';
import { MaterialController } from '../service/MaterialController';
import { ComposeAssistItem, ComposeAssistKind } from '../model/ComposeAssistModels';
import { ComposeAssistViewModel } from '../viewmodel/ComposeAssistViewModel';
import { AppTextStyle, AppTextRole } from '../common/styles/AppVisualStyles';
import { AppSearch } from '../common/components/AppSearch';
import { SegmentButtonV2Items, SegmentButtonV2ItemOptions } from '@kit.ArkUI';
import { AppSegmentButton } from '../common/components/AppSegmentButton';
import { AppVirtualPagedList } from '../common/components/AppVirtualPagedList';
import { CachedNetworkImage } from './CachedNetworkImage';
import { SocialUserRow } from './SocialUserRow';
import { WeiboUser } from '../model/WeiboModels';

@ComponentV2
export struct ComposeAssistPanel {
  @Require @Param model: ComposeAssistViewModel;
  @Param glassSurface: boolean = false;
  @Event onLogin: () => void = (): void => {};
  @Event onInsert: (text: string) => void = (_text: string): void => {};
  private readonly emotionScroller: Scroller = new Scroller();
  @Local emotionColumns: number = 1;

  @Computed
  get emotionSegments(): SegmentButtonV2Items {
    return new SegmentButtonV2Items(this.model.categories.map((category: string): SegmentButtonV2ItemOptions => {
      return { text: category.length > 0 ? category : $r('app.string.compose_emotion_default') };
    }));
  }

  private updateEmotionColumns(viewportWidth: number): void {
    try {
      const uiContext = this.getUIContext();
      const context = uiContext.getHostContext();
      if (context === undefined || viewportWidth <= 0) { return; }
      const minimum: number = uiContext.px2vp(context.resourceManager.getNumber($r('app.float.compose_emotion_cell_min').id));
      const gap: number = uiContext.px2vp(context.resourceManager.getNumber($r('app.float.space_8').id));
      this.emotionColumns = Math.max(1, Math.floor((viewportWidth + gap) / (minimum + gap)));
    } catch (error) {
      console.warn('ComposeAssistPanel.updateEmotionColumns failed');
    }
  }

  @Monitor('model.category')
  private emotionCategoryChanged(): void {
    if (this.model.kind === ComposeAssistKind.EMOTIONS) { this.emotionScroller.scrollToIndex(0, false); }
  }

  private glassActive(): boolean {
    return this.glassSurface && MaterialController.sheetGlassActive(appSettings.immersiveOn);
  }
  private primaryColor(): ResourceColor {
    return this.glassActive() ? $r('sys.color.font_primary') : $r('app.color.hm_text_primary');
  }
  private secondaryColor(): ResourceColor {
    return this.glassActive() ? $r('sys.color.font_secondary') : $r('app.color.hm_text_secondary');
  }

  private title(): Resource {
    return this.model.kind === ComposeAssistKind.USERS ? $r('app.string.compose_mention') :
      (this.model.kind === ComposeAssistKind.TOPICS ? $r('app.string.compose_topic') : $r('app.string.compose_emotion'));
  }
  private keys(): string[] { return this.model.visibleItems().map((item: ComposeAssistItem): string => item.id); }
  private item(id: string): ComposeAssistItem { return this.model.items.find((item: ComposeAssistItem): boolean => item.id === id) ?? new ComposeAssistItem('', '', ''); }
  private user(id: string): WeiboUser {
    const item: ComposeAssistItem = this.item(id);
    const user: WeiboUser = new WeiboUser(); user.id = item.id; user.name = item.title; user.avatarUrl = item.imageUrl;
    return user;
  }
  @LocalBuilder
  private AssistRow(item: RepeatItem<string>, _scrolling: boolean) {
    if (this.model.kind === ComposeAssistKind.USERS) {
      SocialUserRow({ user: this.user(item.item), selectionMode: true, inheritMaterial: this.glassActive(),
        onSelect: (): void => this.onInsert(this.item(item.item).insertion) })
    } else {
      Button() {
        Row({ space: $r('app.float.icon_text_gap') }) {
          Text(this.item(item.item).title).attributeModifier(new AppTextStyle(AppTextRole.BODY))
            .fontColor(this.primaryColor()).layoutWeight(1).textAlign(TextAlign.Start)
        }.width('100%')
      }.buttonStyle(ButtonStyleMode.TEXTUAL).width('100%')
        .constraintSize({ minHeight: $r('app.float.menu_item_height') })
        .accessibilityText(this.item(item.item).title)
        .onClick((): void => this.onInsert(this.item(item.item).insertion))
    }
  }
  @LocalBuilder
  private EmotionGrid() {
    Grid(this.emotionScroller) {
      Repeat<ComposeAssistItem>(this.model.visibleItems())
        .each((entry: RepeatItem<ComposeAssistItem>) => {
          GridItem() {
            Button({ type: ButtonType.Normal }) {
              if (entry.item.imageUrl.length > 0) {
                Stack() {
                  CachedNetworkImage({ imageUrl: entry.item.imageUrl, fitMode: ImageFit.Contain, small: true,
                    failureLabel: entry.item.title })
                }
                .width($r('app.float.compose_emotion_image_size')).height($r('app.float.compose_emotion_image_size'))
                .accessibilityLevel('no-hide-descendants')
              } else {
                Text(entry.item.title).attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
                  .fontColor(this.primaryColor()).textAlign(TextAlign.Center)
                  .accessibilityLevel('no-hide-descendants')
              }
            }
            .buttonStyle(ButtonStyleMode.TEXTUAL).width('100%')
            .constraintSize({ minHeight: $r('app.float.compose_emotion_cell_min') })
            .padding($r('app.float.space_4')).borderRadius($r('app.float.radius_control'))
            .accessibilityText(entry.item.title)
            .onClick((): void => this.onInsert(entry.item.insertion))
          }
          .constraintSize({ minHeight: $r('app.float.compose_emotion_cell_min') })
        })
        .key((entry: ComposeAssistItem): string => entry.id)
        .virtualScroll()
    }
    .columnsTemplate('repeat(' + this.emotionColumns.toString() + ', 1fr)')
    .columnsGap($r('app.float.space_8')).rowsGap($r('app.float.space_8'))
    .width('100%').layoutWeight(1).scrollBar(BarState.Auto)
    .onAreaChange((_oldArea: Area, newArea: Area): void => this.updateEmotionColumns(Number(newArea.width)))
  }
  @Builder
  private FailureContent() {
    Column({ space: $r('app.float.space_8') }) {
      if (this.model.error !== '') {
        Text(this.model.error).attributeModifier(new AppTextStyle(AppTextRole.SECONDARY)).fontColor($r('app.color.hm_error'))
        Button($r('app.string.compose_assist_retry')).fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
          .constraintSize({ minHeight: $r('app.float.control_min_height') }).enabled(!this.model.loading)
          .onClick((): void => { this.model.load(); })
      }
      if (this.model.requiresLogin) {
        Button($r('app.string.action_login')).fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
          .constraintSize({ minHeight: $r('app.float.control_min_height') }).onClick((): void => this.onLogin())
      }
    }.width('100%')
  }

  @LocalBuilder
  private ListStatus() {
    if (this.model.kind !== ComposeAssistKind.EMOTIONS && this.model.items.length > 0 &&
      (this.model.loading || this.model.error !== '' || this.model.requiresLogin)) {
      ListItem() {
        Column({ space: $r('app.float.space_8') }) {
          if (this.model.loading) {
            LoadingProgress().width($r('app.float.icon_button_size')).height($r('app.float.icon_button_size'))
          } else {
            this.FailureContent()
          }
        }.width('100%').padding($r('app.float.space_8'))
      }
    }
  }

  build() {
    Column({ space: $r('app.float.space_12') }) {
      Text(this.title()).attributeModifier(new AppTextStyle(AppTextRole.SECTION)).fontColor(this.primaryColor())
      if (this.model.kind !== ComposeAssistKind.EMOTIONS) {
        AppSearch({ text: this.model.keyword, placeholder: $r('app.string.compose_assist_search'),
          inheritMaterial: this.glassActive(),
          onChange: (text: string): void => this.model.search(text),
          onSubmit: (text: string): void => { if (text !== this.model.keyword) { this.model.search(text); } } })
      } else {
        if (this.model.categories.length > 0) {
          AppSegmentButton({ items: this.emotionSegments,
            config: { maxFontScale: 2 },
            selectedIndex: Math.max(0, this.model.categories.indexOf(this.model.category)),
            onSelectedIndexChange: (index: number): void => {
              const category: string | undefined = this.model.categories[index];
              if (category !== undefined) { this.model.category = category; }
            } })
        }
      }
      if ((this.model.items.length === 0 || this.model.kind === ComposeAssistKind.EMOTIONS) &&
        (this.model.error !== '' || this.model.requiresLogin)) {
        this.FailureContent()
      }
      if (this.model.cached) {
        Text($r('app.string.compose_emotion_cached')).attributeModifier(new AppTextStyle(AppTextRole.METADATA))
          .fontColor(this.secondaryColor())
      }
      if (this.model.loading && (this.model.items.length === 0 || this.model.kind === ComposeAssistKind.EMOTIONS)) { LoadingProgress().width($r('app.float.icon_button_size')).height($r('app.float.icon_button_size')) }
      if (this.model.items.length === 0 && !this.model.loading && this.model.error === '') {
        Text(this.model.keyword.trim().length === 0 && this.model.kind !== ComposeAssistKind.EMOTIONS ?
          $r('app.string.compose_assist_hint') : $r('app.string.compose_assist_empty'))
          .attributeModifier(new AppTextStyle(AppTextRole.SECONDARY)).fontColor(this.secondaryColor())
      }
      if (this.model.kind === ComposeAssistKind.TOPICS && this.model.keyword.trim().replace(/#/g, '').length > 0) {
        Button($r('app.string.compose_topic_manual')).fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
          .constraintSize({ minHeight: $r('app.float.control_min_height') })
          .onClick((): void => this.onInsert('#' + this.model.keyword.trim().replace(/#/g, '') + '#'))
      }
      if (this.model.kind === ComposeAssistKind.EMOTIONS) {
        this.EmotionGrid()
      } else {
        AppVirtualPagedList({ itemKeys: this.keys(), horizontalGutter: 0, itemContent: this.AssistRow,
          hasMore: this.model.hasMore, loadingMore: this.model.loading, loadMoreBlocked: this.model.error !== '',
          trailingContent: this.ListStatus,
          onLoadMore: (): void => { this.model.loadMore(); } }).layoutWeight(1)
      }
    }.width('100%').height('100%').padding($r('app.float.content_card_padding'))
      .backgroundColor(this.glassActive() ? Color.Transparent : $r('app.color.hm_compose_surface'))
  }
}
