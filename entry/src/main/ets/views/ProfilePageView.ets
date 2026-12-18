import { PostCategory, PostFilter } from '../service/PostFilter';
import { PostCategoryBar } from './PostCategoryBar';
import { AppIconName } from '../common/constants/AppIconName';
import { AppIconButton } from '../common/components/AppIconButton';
import { AppTextStyle, AppTextRole } from '../common/styles/AppVisualStyles';
import { UserRouteParam, WeiboPost } from '../model/WeiboModels';
import { ProfileViewModel } from '../viewmodel/ProfileViewModel';
import { CommonConstants } from '../common/constants/CommonConstants';
import { scrollers } from '../service/ScrollerRegistry';
import { safeArea } from '../service/SafeAreaController';
import { ResponsiveContent } from './ResponsiveContent';
import { ProfileContent } from './ProfileContent';
import { WeiboPostCard } from './WeiboPostCard';
import { AppVirtualPagedList } from '../common/components/AppVirtualPagedList';
import { ListItemKeys } from '../service/ListItemKeys';

@ComponentV2
export struct ProfilePageView {
  @Param navPathStack: NavPathStack = new NavPathStack();
  @Param routeParam: UserRouteParam = new UserRouteParam('', '');
  aboutToDisappear(): void { this.viewModel.invalidate(); }

  private viewModel: ProfileViewModel = new ProfileViewModel();
  @Local category: PostCategory = PostCategory.ALL;
  @Local viewportHeightVp: number = 0;

  aboutToAppear(): void {
    this.viewModel.load(this.routeParam.userId);
  }

  private tryLoadMore(): void {
    if (!this.viewModel.loadMoreFailed) {
      this.viewModel.loadMore();
    }
  }

  @Computed
  get visiblePosts(): WeiboPost[] {
    return this.category === PostCategory.ALL ? this.viewModel.posts :
      this.viewModel.posts.filter((post: WeiboPost): boolean => PostFilter.matches(post, this.category));
  }

  @Builder
  private listLeadingContent() {
    ListItem() {
      Column({ space: $r('app.float.space_12') }) {
        Row().height(safeArea.contentTopInsetVp).margin({ bottom: $r('app.float.space_4') })
        ProfileContent({
          viewModel: this.viewModel,
          navPathStack: this.navPathStack
        })
        if (this.viewModel.posts.length > 0) {
          PostCategoryBar({ selected: this.category, empty: this.visiblePosts.length === 0,
          more: this.viewModel.hasMore && !this.viewModel.loadingMore && !this.viewModel.loadMoreFailed,
          onSelect: (category: PostCategory): void => { this.category = category; },
          onMore: (): void => { this.viewModel.loadMore(); } })
        }
      }.width('100%')
    }
    .margin({ bottom: $r('app.float.space_12') })
  }

  @Builder
  private postItem(item: RepeatItem<string>, scrolling: boolean) {
    this.renderPost(ListItemKeys.postAtKey(this.visiblePosts, item.index, item.item), scrolling)
  }

  @Builder
  private renderPost(post: WeiboPost | undefined, scrolling: boolean) {
    if (post) {
      WeiboPostCard({ post: post, navPathStack: this.navPathStack, scrolling: scrolling })
        .margin({ bottom: $r('app.float.space_12') })
    }
  }

  @Builder
  private listTrailingContent() {
    if (this.viewModel.posts.length === 0) {
      ListItem() { Row().height(CommonConstants.shortContentScrollDistance(this.viewportHeightVp)) }
    }
    if (this.viewModel.loadingMore) {
      ListItem() {
        Row({ space: $r('app.float.space_8') }) {
          LoadingProgress().width($r('app.float.progress_size')).height($r('app.float.progress_size'))
          Text($r('app.string.loading_more')).attributeModifier(new AppTextStyle(AppTextRole.BODY)).fontColor($r('app.color.hm_text_secondary'))
        }.width('100%').justifyContent(FlexAlign.Center).padding($r('app.float.space_12'))
      }
    } else if (this.viewModel.loadMoreFailed) {
      ListItem() {
        Row() {
          AppIconButton({ icon: AppIconName.REFRESH, label: $r('app.string.action_retry'),
            onTap: (): void => { this.viewModel.loadMore(); } })
        }.width('100%').justifyContent(FlexAlign.Center)
      }
    }
  }

  build() {
    ResponsiveContent() {
      AppVirtualPagedList({
        itemKeys: ListItemKeys.posts(this.visiblePosts),
        scroller: scrollers.profilePage,
        cachedCount: CommonConstants.POST_LIST_CACHED_COUNT,
        reuseItems: false,
        prefetchDistance: CommonConstants.AUTO_LOAD_MORE_THRESHOLD,
        hasMore: this.viewModel.hasMore,
        loadingMore: this.viewModel.loadingMore,
        loadMoreBlocked: this.visiblePosts.length === 0 || this.viewModel.loadMoreFailed,
        contentEndOffset: safeArea.contentBottomInsetVp,
        leadingContent: this.listLeadingContent.bind(this),
        itemContent: this.postItem.bind(this),
        trailingContent: this.listTrailingContent.bind(this),
        onLoadMore: () => this.tryLoadMore(),
        onViewportHeightChanged: (heightVp: number) => this.viewportHeightVp = heightVp
      })
    }
  }
}
