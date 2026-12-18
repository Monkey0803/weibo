import { AppIconName } from '../common/constants/AppIconName';
import { AppIconButton } from '../common/components/AppIconButton';
import { AppTextStyle, AppTextRole } from '../common/styles/AppVisualStyles';
import { LoadState, RepostListRouteParam, WeiboPost } from '../model/WeiboModels';
import { RepostListViewModel } from '../viewmodel/RepostListViewModel';
import { scrollers } from '../service/ScrollerRegistry';
import { safeArea } from '../service/SafeAreaController';
import { CommonConstants } from '../common/constants/CommonConstants';
import { WeiboPostCard } from './WeiboPostCard';
import { ResponsiveContent } from './ResponsiveContent';
import { AppVirtualPagedList } from '../common/components/AppVirtualPagedList';
import { ListItemKeys } from '../service/ListItemKeys';

@ComponentV2
export struct RepostListPageView {
  @Param navPathStack: NavPathStack = new NavPathStack();
  @Param routeParam: RepostListRouteParam = new RepostListRouteParam('');
  private viewModel: RepostListViewModel = new RepostListViewModel();
  @Local viewportHeightVp: number = 0;
  @Local singlePostHeightVp: number = 0;

  aboutToAppear(): void {
    this.viewModel.load(this.routeParam.postId);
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
      ListItem() { Text($r('app.string.empty_reposts')).attributeModifier(new AppTextStyle(AppTextRole.BODY)).width('100%').textAlign(TextAlign.Center) }
    } else if (this.viewModel.state === LoadState.ERROR) {
      ListItem() { Row() {
        AppIconButton({ icon: AppIconName.REFRESH, label: $r('app.string.action_retry'),
          onTap: (): void => { this.viewModel.load(this.routeParam.postId); } })
      }.width('100%').justifyContent(FlexAlign.Center) }
    }
  }

  @Builder
  private postItem(item: RepeatItem<string>, scrolling: boolean) {
    this.renderPost(ListItemKeys.postAtKey(this.viewModel.posts, item.index, item.item), scrolling)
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
        Column({ space: $r('app.float.space_8') }) {
          Text(this.viewModel.loadMoreErrorMessage.length > 0
            ? this.viewModel.loadMoreErrorMessage : $r('app.string.error_api_unavailable')).attributeModifier(new AppTextStyle(AppTextRole.BODY))
            .fontColor($r('app.color.hm_error')).textAlign(TextAlign.Center)
          AppIconButton({ icon: AppIconName.REFRESH, label: $r('app.string.action_retry'),
            onTap: (): void => { this.viewModel.loadMore(); } })
        }.width('100%').padding($r('app.float.space_12'))
      }
    }
  }

  build() {
    ResponsiveContent() {
      AppVirtualPagedList({
        itemKeys: ListItemKeys.posts(this.viewModel.posts),
        scroller: scrollers.repostList,
        cachedCount: CommonConstants.POST_LIST_CACHED_COUNT,
        reuseItems: false,
        prefetchDistance: CommonConstants.AUTO_LOAD_MORE_THRESHOLD,
        hasMore: this.viewModel.hasMore,
        loadingMore: this.viewModel.loadingMore,
        loadMoreBlocked: this.viewModel.loadMoreFailed,
        contentEndOffset: this.viewModel.posts.length <= 1 ? CommonConstants.shortContentEndOffset(this.viewportHeightVp,
          safeArea.contentTopInsetVp + (this.viewModel.posts.length === 1
            ? this.singlePostHeightVp : CommonConstants.shortContentScrollDistance(this.viewportHeightVp))) : 0,
        leadingContent: this.listLeadingContent.bind(this),
        itemContent: this.postItem.bind(this),
        trailingContent: this.listTrailingContent.bind(this),
        onLoadMore: () => this.viewModel.loadMore(),
        onViewportHeightChanged: (heightVp: number) => this.viewportHeightVp = heightVp
      })
    }
  }
}
