import { ComposeAssistItem, ComposeAssistKind } from '../model/ComposeAssistModels';
import { ComposeAssistViewModel } from '../viewmodel/ComposeAssistViewModel';
import { AppTextStyle, AppTextRole } from '../common/styles/AppVisualStyles';
import { AppSearch } from '../common/components/AppSearch';
import { AppVirtualPagedList } from '../common/components/AppVirtualPagedList';
import { CachedNetworkImage } from './CachedNetworkImage';
import { SocialUserRow } from './SocialUserRow';
import { WeiboUser } from '../model/WeiboModels';

@ComponentV2
export struct ComposeAssistPanel {
  @Require @Param model: ComposeAssistViewModel;
  @Event onLogin: () => void = (): void => {};
  @Event onInsert: (text: string) => void = (_text: string): void => {};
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
      SocialUserRow({ user: this.user(item.item), selectionMode: true,
        onSelect: (): void => this.onInsert(this.item(item.item).insertion) })
    } else {
      Button() {
        Row({ space: $r('app.float.icon_text_gap') }) {
          if (this.model.kind === ComposeAssistKind.EMOTIONS) {
            Stack() { CachedNetworkImage({ imageUrl: this.item(item.item).imageUrl, fitMode: ImageFit.Contain }) }
              .width($r('app.float.icon_button_size')).height($r('app.float.icon_button_size'))
              .accessibilityLevel('no-hide-descendants')
          }
          Text(this.item(item.item).title).attributeModifier(new AppTextStyle(AppTextRole.BODY))
            .fontColor($r('app.color.hm_text_primary')).layoutWeight(1).textAlign(TextAlign.Start)
        }.width('100%')
      }.buttonStyle(ButtonStyleMode.TEXTUAL).width('100%')
        .constraintSize({ minHeight: $r('app.float.menu_item_height') })
        .accessibilityText(this.item(item.item).title)
        .onClick((): void => this.onInsert(this.item(item.item).insertion))
    }
  }
  build() {
    Column({ space: $r('app.float.space_12') }) {
      Text(this.title()).attributeModifier(new AppTextStyle(AppTextRole.SECTION)).fontColor($r('app.color.hm_text_primary'))
      if (this.model.kind !== ComposeAssistKind.EMOTIONS) {
        AppSearch({ text: this.model.keyword, placeholder: $r('app.string.compose_assist_search'),
          onChange: (text: string): void => this.model.search(text),
          onSubmit: (text: string): void => { if (text !== this.model.keyword) { this.model.search(text); } } })
      } else {
        Scroll() {
          Row({ space: $r('app.float.space_8') }) {
            ForEach(this.model.categories, (category: string) => {
              Button(category.length > 0 ? category : $r('app.string.compose_emotion_default'))
                .fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
                .buttonStyle(this.model.category === category ? ButtonStyleMode.EMPHASIZED : ButtonStyleMode.TEXTUAL)
                .constraintSize({ minHeight: $r('app.float.control_min_height') })
                .onClick((): void => { this.model.category = category; })
            }, (category: string): string => category)
          }
        }.width('100%').scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off)
      }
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
      if (this.model.cached) {
        Text($r('app.string.compose_emotion_cached')).attributeModifier(new AppTextStyle(AppTextRole.METADATA))
          .fontColor($r('app.color.hm_text_secondary'))
      }
      if (this.model.loading) { LoadingProgress().width($r('app.float.icon_button_size')).height($r('app.float.icon_button_size')) }
      if (this.model.items.length === 0 && !this.model.loading && this.model.error === '') {
        Text(this.model.keyword.trim().length === 0 && this.model.kind !== ComposeAssistKind.EMOTIONS ?
          $r('app.string.compose_assist_hint') : $r('app.string.compose_assist_empty'))
          .attributeModifier(new AppTextStyle(AppTextRole.SECONDARY)).fontColor($r('app.color.hm_text_secondary'))
      }
      if (this.model.kind === ComposeAssistKind.TOPICS && this.model.keyword.trim().replace(/#/g, '').length > 0) {
        Button($r('app.string.compose_topic_manual')).fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
          .constraintSize({ minHeight: $r('app.float.control_min_height') })
          .onClick((): void => this.onInsert('#' + this.model.keyword.trim().replace(/#/g, '') + '#'))
      }
      AppVirtualPagedList({ itemKeys: this.keys(), horizontalGutter: 0, itemContent: this.AssistRow.bind(this),
        hasMore: this.model.hasMore, loadingMore: this.model.loading, loadMoreBlocked: this.model.error !== '',
        onLoadMore: (): void => { this.model.load(); } }).layoutWeight(1)
      if (this.model.hasMore) {
        Button($r('app.string.compose_assist_more')).fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
          .constraintSize({ minHeight: $r('app.float.control_min_height') }).enabled(!this.model.loading)
          .onClick((): void => { this.model.load(); })
      }
    }.width('100%').height('100%').padding($r('app.float.content_card_padding'))
      .backgroundColor($r('app.color.hm_compose_surface'))
  }
}
