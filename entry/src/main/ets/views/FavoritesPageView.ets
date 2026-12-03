import { AppTextStyle, AppTextRole } from '../common/styles/AppVisualStyles';
import { LoadState, WeiboPost } from '../model/WeiboModels';
import { FavoritesViewModel } from '../viewmodel/FavoritesViewModel';
import { authViewModel } from '../viewmodel/AuthViewModel';
import { postInteractionViewModel } from '../viewmodel/PostInteractionViewModel';
import { RouterConstants } from '../common/constants/RouterConstants';
import { scrollers } from '../service/ScrollerRegistry';
import { safeArea } from '../service/SafeAreaController';
import { CommonConstants } from '../common/constants/CommonConstants';
import { WeiboPostCard } from './WeiboPostCard';
import { ResponsiveContent } from './ResponsiveContent';
import { AppVirtualPagedList } from '../common/components/AppVirtualPagedList';
import { ListItemKeys } from '../service/ListItemKeys';

@ComponentV2
export struct FavoritesPageView {
  @Param navPathStack: NavPathStack = new NavPathStack();
  @Param viewModel: FavoritesViewModel = new FavoritesViewModel();
  @Local viewportHeightVp: number = 0;
  @Local singlePostHeightVp: number = 0;

  @Computed
  get visiblePosts(): WeiboPost[] {
    return this.viewModel.posts.filter((post: WeiboPost): boolean =>
      postInteractionViewModel.favorited(post) && !postInteractionViewModel.deleted(post));
  }
  private authState = authViewModel;
  @Monitor('authState.userId', 'authState.loggedIn')
  private accountChanged(): void {
    this.viewModel.clear();
    if (this.authState.loggedIn) { this.viewModel.load(this.authState.userId); }
  }
  aboutToDisappear(): void { this.viewModel.invalidate(); }

  aboutToAppear(): void {
    this.viewModel.load(authViewModel.userId);
  }

  @Builder
  private listLeadingContent() {
    ListItem() { Row().height(safeArea.contentTopInsetVp) }
      .margin({ bottom: $r('app.float.space_16') })
    if (this.viewModel.state === LoadState.LOADING) {
      ListItem() {
        Row() { LoadingProgress().width($r('app.float.progress_size')).height($r('app.float.progress_size')) }
          .width('100%').justifyContent(FlexAlign.Center).padding($r('app.float.space_20'))
      }
    } else if (this.viewModel.state === LoadState.EMPTY) {
      ListItem() { Text($r('app.string.favorites_empty')).attributeModifier(new AppTextStyle(AppTextRole.BODY)).width('100%').textAlign(TextAlign.Center) }
    } else if (this.viewModel.state === LoadState.ERROR) {
      ListItem() {
        Text(this.viewModel.errorMessage.length > 0 ? this.viewModel.errorMessage : $r('app.string.error_api_unavailable'))
          .attributeModifier(new AppTextStyle(AppTextRole.BODY)).fontColor($r('app.color.hm_error')).width('100%')
      }
      if (this.viewModel.authRequired) {
        ListItem() { Button($r('app.string.action_login')).fontSize($r('app.float.type_body_size'))
          .constraintSize({ minHeight: $r('app.float.control_min_height') })
          .onClick(() => this.navPathStack.pushPath(new NavPathInfo(RouterConstants.PAGE_LOGIN, ''))) }
      }
      ListItem() { Button($r('app.string.action_retry')).fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
                     .type(ButtonType.Normal).borderRadius($r('app.float.radius_control'))
                     .padding({ left: $r('app.float.space_16'), right: $r('app.float.space_16'),
                       top: $r('app.float.space_8'), bottom: $r('app.float.space_8') }).buttonStyle(ButtonStyleMode.TEXTUAL)
        .width('100%').onClick(() => this.viewModel.load(authViewModel.userId))
                   .constraintSize({ minHeight: $r('app.float.control_min_height') }) }
    }
  }

  @Builder
  private postItem(index: number, scrolling: boolean, key: string) {
    this.renderPost(ListItemKeys.postAtKey(this.visiblePosts, index, key), scrolling)
  }

  @Builder
  private renderPost(post: WeiboPost | undefined, scrolling: boolean) {
    if (post) {
      WeiboPostCard({ post: post, navPathStack: this.navPathStack, scrolling: scrolling })
        .margin({ bottom: $r('app.float.space_12') })
        .onAreaChange((_oldArea: Area, newArea: Area) => this.singlePostHeightVp = Number(newArea.height))
    }
  }

  @Builder
  private listTrailingContent() {
    if (this.visiblePosts.length === 0) {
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
        Column({ space: $r('app.float.space_8') }) {
          Text(this.viewModel.loadMoreErrorMessage.length > 0
            ? this.viewModel.loadMoreErrorMessage : $r('app.string.error_api_unavailable')).attributeModifier(new AppTextStyle(AppTextRole.BODY))
            .fontColor($r('app.color.hm_error')).textAlign(TextAlign.Center)
          Button($r('app.string.action_retry')).fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
            .type(ButtonType.Normal).borderRadius($r('app.float.radius_control'))
            .padding({ left: $r('app.float.space_16'), right: $r('app.float.space_16'),
              top: $r('app.float.space_8'), bottom: $r('app.float.space_8') }).buttonStyle(ButtonStyleMode.TEXTUAL)
            .onClick(() => this.viewModel.loadMore())
          .constraintSize({ minHeight: $r('app.float.control_min_height') })
        }.width('100%').padding($r('app.float.space_12'))
      }
    }
  }

  build() {
    ResponsiveContent() {
      Refresh({ refreshing: this.viewModel.refreshing, promptText: $r('app.string.pull_to_refresh') }) {
      AppVirtualPagedList({
        itemKeys: ListItemKeys.posts(this.visiblePosts),
        scroller: scrollers.favorites,
        cachedCount: CommonConstants.POST_LIST_CACHED_COUNT,
        reuseItems: false,
        prefetchDistance: CommonConstants.AUTO_LOAD_MORE_THRESHOLD,
        hasMore: this.viewModel.hasMore,
        loadingMore: this.viewModel.loadingMore,
        loadMoreBlocked: this.viewModel.loadMoreFailed,
        contentEndOffset: this.visiblePosts.length <= 1 ? CommonConstants.shortContentEndOffset(this.viewportHeightVp,
          safeArea.contentTopInsetVp + (this.visiblePosts.length === 1
            ? this.singlePostHeightVp : CommonConstants.shortContentScrollDistance(this.viewportHeightVp))) : 0,
        leadingContent: this.listLeadingContent.bind(this),
        itemContent: this.postItem.bind(this),
        trailingContent: this.listTrailingContent.bind(this),
        onLoadMore: () => this.viewModel.loadMore(),
        onViewportHeightChanged: (heightVp: number) => this.viewportHeightVp = heightVp
      })
      }.width('100%').height('100%').onRefreshing(() => this.viewModel.load(authViewModel.userId))
    }
  }
}
