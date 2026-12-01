import { EntitySearchRouteParam, LoadState, WeiboPost } from '../model/WeiboModels';
import { SearchViewModel } from '../viewmodel/SearchViewModel';
import { scrollers } from '../service/ScrollerRegistry';
import { safeArea } from '../service/SafeAreaController';
import { CommonConstants } from '../common/constants/CommonConstants';
import { WeiboPostCard } from './WeiboPostCard';
import { ResponsiveContent } from './ResponsiveContent';
import { AppVirtualPagedList } from '../common/components/AppVirtualPagedList';
import { ListItemKeys } from '../service/ListItemKeys';

@ComponentV2
export struct EntitySearchPageView {
  @Param navPathStack: NavPathStack = new NavPathStack();
  @Param routeParam: EntitySearchRouteParam = new EntitySearchRouteParam('', '');
  private viewModel: SearchViewModel = new SearchViewModel();
  @Local viewportHeightVp: number = 0;
  @Local singlePostHeightVp: number = 0;

  aboutToAppear(): void {
    this.viewModel.exactTopic = this.routeParam.topicName;
    this.viewModel.query = this.routeParam.query;
    this.viewModel.search(this.routeParam.query);
  }

  @Builder
  private listLeadingContent() {
    ListItem() { Row().height(safeArea.contentTopInsetVp) }
      .margin({ bottom: $r('app.float.space_l') })
    if (this.viewModel.state === LoadState.LOADING) {
      ListItem() {
        Row() { LoadingProgress().width($r('app.float.progress_size')).height($r('app.float.progress_size')) }
          .width('100%').justifyContent(FlexAlign.Center).padding($r('app.float.space_xl'))
      }
    } else if (this.viewModel.state === LoadState.EMPTY) {
      ListItem() {
        Column({ space: $r('app.float.space_s') }) {
          Text($r('app.string.empty_search')).width('100%').textAlign(TextAlign.Center)
            .fontColor($r('app.color.hm_text_secondary'))
          if (this.viewModel.manualMoreRequired) {
            Button($r('app.string.search_continue_topic'))
              .buttonStyle(ButtonStyleMode.TEXTUAL)
              .onClick(() => this.viewModel.continueFilteredSearch())
          }
        }.width('100%')
      }
    } else if (this.viewModel.state === LoadState.ERROR) {
      ListItem() {
        Column({ space: $r('app.float.space_s') }) {
          Text(this.viewModel.errorMessage.length > 0 ?
            this.viewModel.errorMessage : $r('app.string.error_api_unavailable'))
            .fontColor($r('app.color.hm_error')).textAlign(TextAlign.Center)
          Button($r('app.string.action_retry')).buttonStyle(ButtonStyleMode.TEXTUAL)
            .onClick(() => this.viewModel.search(this.routeParam.query))
        }.width('100%')
      }
    }
  }

  @Builder
  private postItem(index: number, scrolling: boolean, key: string) {
    this.renderPost(ListItemKeys.postAtKey(this.viewModel.posts, index, key), scrolling)
  }

  @Builder
  private renderPost(post: WeiboPost | undefined, scrolling: boolean) {
    if (post) {
      WeiboPostCard({ post: post, navPathStack: this.navPathStack, scrolling: scrolling })
        .margin({ bottom: $r('app.float.space_m') })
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
        Row() { LoadingProgress().width($r('app.float.progress_size')).height($r('app.float.progress_size')) }
          .width('100%').justifyContent(FlexAlign.Center).padding($r('app.float.space_l'))
      }
    } else if (this.viewModel.loadMoreFailed) {
      ListItem() { Button($r('app.string.action_retry')).buttonStyle(ButtonStyleMode.TEXTUAL)
        .width('100%').onClick(() => this.viewModel.loadMore()) }
    } else if (this.viewModel.manualMoreRequired && this.viewModel.posts.length > 0) {
      ListItem() { Button($r('app.string.search_continue_topic')).buttonStyle(ButtonStyleMode.TEXTUAL)
        .width('100%').onClick(() => this.viewModel.continueFilteredSearch()) }
    }
  }

  build() {
    ResponsiveContent() {
      AppVirtualPagedList({
        itemKeys: ListItemKeys.posts(this.viewModel.posts),
        scroller: scrollers.entitySearch,
        cachedCount: CommonConstants.POST_LIST_CACHED_COUNT,
        prefetchDistance: CommonConstants.AUTO_LOAD_MORE_THRESHOLD,
        hasMore: this.viewModel.hasMore && !this.viewModel.manualMoreRequired,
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
