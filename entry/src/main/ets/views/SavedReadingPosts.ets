import { confirmRemoval } from '../common/components/ConfirmRemoval';
import { AppSearch } from '../common/components/AppSearch';
import { AppIconButton } from '../common/components/AppIconButton';
import { AppIconName } from '../common/constants/AppIconName';
import { AppTextRole, AppTextStyle } from '../common/styles/AppVisualStyles';
import { RouterConstants } from '../common/constants/RouterConstants';
import { PostRouteParam, WeiboPost } from '../model/WeiboModels';
import { ReadingEntry, ReadingStore, readingStore } from '../service/ReadingStore';
import { safeArea } from '../service/SafeAreaController';
import { ResponsiveContent } from './ResponsiveContent';

@ComponentV2
export struct SavedReadingPosts {
  @Require @Param navPathStack: NavPathStack;
  @Local store: ReadingStore = readingStore;
  @Local query: string = '';
  @Local selected: string = '';

  private confirmRemove(item: ReadingEntry): void {
    const revision = this.store.accountRevision;
    confirmRemoval(this.getUIContext(), $r('app.string.reading_delete_title'), $r('app.string.reading_delete_notice'),
      $r('app.string.reading_delete_confirm'), (): void => {
        if (revision !== this.store.accountRevision) { return; }
        this.store.remove(item.id);
        if (this.store.failed) { return; }
        this.selected = '';
        if (!this.store.hasSavedPosts()) { this.resetSearch(); }
      });
  }

  @Monitor('store.accountRevision')
  resetSearch(): void {
    this.query = '';
    this.selected = '';
  }

  @Computed
  get history(): ReadingEntry[] { return this.store.search(this.store.data.history, this.query); }

  @Computed
  get hot(): ReadingEntry[] { return this.store.search(this.store.data.hot, this.query); }

  @Computed
  get following(): ReadingEntry[] { return this.store.search(this.store.data.following, this.query); }

  private open(item: ReadingEntry): void {
    const post = new WeiboPost();
    post.id = item.id;
    post.user.name = item.author;
    post.text = item.text;
    this.navPathStack.pushPath(new NavPathInfo(RouterConstants.PAGE_DETAIL, new PostRouteParam(post)));
  }

  @Builder
  private entries(group: string, label: ResourceStr, items: ReadingEntry[]) {
    if (items.length > 0) {
      Text(label).attributeModifier(new AppTextStyle(AppTextRole.SECTION))
        .fontColor($r('app.color.hm_text_secondary'))
      ForEach(items, (item: ReadingEntry) => {
        Column({ space: $r('app.float.space_8') }) {
          Row() {
            Text(item.author).attributeModifier(new AppTextStyle(AppTextRole.BODY))
              .fontColor($r('app.color.hm_text_primary')).layoutWeight(1)
            AppIconButton({ icon: AppIconName.REMOVE_HISTORY, label: $r('app.string.reading_delete', item.author),
              onTap: (): void => this.confirmRemove(item) })
          }.width('100%')
          Text(item.text).attributeModifier(new AppTextStyle(AppTextRole.BODY))
            .fontColor($r('app.color.hm_text_primary')).width('100%')
            .maxLines(this.selected === group + item.id ? undefined : 3)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          if (this.selected === group + item.id && item.quote) {
            Text(item.quote).attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
              .fontColor($r('app.color.hm_text_secondary')).width('100%')
          }
          Button(this.selected === group + item.id ? $r('app.string.reading_fold') : $r('app.string.reading_expand'))
            .buttonStyle(ButtonStyleMode.TEXTUAL)
            .onClick((): void => { this.selected = this.selected === group + item.id ? '' : group + item.id; })
          if (this.selected === group + item.id) {
            Button($r('app.string.reading_online')).buttonStyle(ButtonStyleMode.TEXTUAL)
              .onClick((): void => this.open(item))
          }
        }.width('100%')
      }, (item: ReadingEntry): string => this.store.accountRevision.toString() + ':' + item.id)
    }
  }

  build() {
    Column({ space: $r('app.float.space_12') }) {
      if (this.store.hasSavedPosts()) {
        AppSearch({ text: this.query, placeholder: $r('app.string.reading_search'),
          onChange: (value: string): void => { this.query = value; } })
        if (this.history.length + this.hot.length + this.following.length === 0) {
          Text($r('app.string.empty_search')).attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
            .fontColor($r('app.color.hm_text_secondary'))
        }
        this.entries('history', $r('app.string.reading_history'), this.history)
        this.entries('following', $r('app.string.reading_following'), this.following)
        this.entries('hot', $r('app.string.reading_offline'), this.hot)
      } else {
        Text($r('app.string.empty_feed')).attributeModifier(new AppTextStyle(AppTextRole.BODY))
          .fontColor($r('app.color.hm_text_secondary'))
      }
    }.width('100%')
  }
}

@ComponentV2
export struct OfflineReadingPage {
  @Require @Param navPathStack: NavPathStack;

  build() {
    ResponsiveContent() {
      Scroll() {
        Column() {
          Row().height(safeArea.contentTopInsetVp)
          SavedReadingPosts({ navPathStack: this.navPathStack })
          if (readingStore.failed) {
            Text($r('app.string.reading_failed')).attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
              .fontColor($r('app.color.hm_error'))
          }
        }.width('100%').padding({ left: $r('app.float.page_gutter'), right: $r('app.float.page_gutter'),
          bottom: safeArea.bottomInsetVp })
      }.width('100%').height('100%').align(Alignment.TopStart)
    }
  }
}
