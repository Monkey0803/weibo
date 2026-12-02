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
  @Local viewportHeightVp: number = 0;

  aboutToAppear(): void {
    this.viewModel.load(this.routeParam.userId);
  }

  private tryLoadMore(): void {
    if (!this.viewModel.loadMoreFailed) {
      this.viewModel.loadMore();
    }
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
      }.width('100%')
    }
    .margin({ bottom: $r('app.float.space_12') })
  }

  @Builder
  private postItem(index: number, scrolling: boolean, key: string) {
    this.renderPost(ListItemKeys.postAtKey(this.viewModel.posts, index, key), scrolling)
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
        Button($r('app.string.action_retry')).fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
          .type(ButtonType.Normal).borderRadius($r('app.float.radius_control'))
          .padding({ left: $r('app.float.space_16'), right: $r('app.float.space_16'),
            top: $r('app.float.space_8'), bottom: $r('app.float.space_8') }).buttonStyle(ButtonStyleMode.TEXTUAL).width('100%')
          .onClick(() => this.viewModel.loadMore())
        .constraintSize({ minHeight: $r('app.float.control_min_height') })
      }
    }
  }

  build() {
    ResponsiveContent() {
      AppVirtualPagedList({
        itemKeys: ListItemKeys.posts(this.viewModel.posts),
        scroller: scrollers.profilePage,
        cachedCount: CommonConstants.POST_LIST_CACHED_COUNT,
        prefetchDistance: CommonConstants.AUTO_LOAD_MORE_THRESHOLD,
        hasMore: this.viewModel.hasMore,
        loadingMore: this.viewModel.loadingMore,
        loadMoreBlocked: this.viewModel.loadMoreFailed,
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
