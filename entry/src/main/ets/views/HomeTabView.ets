import { LoadState, WeiboPost } from '../model/WeiboModels';
import { RouterConstants } from '../common/constants/RouterConstants';
import { feedViewModel } from '../viewmodel/FeedViewModel';
import { deviceService } from '../service/DeviceService';
import { scrollers } from '../service/ScrollerRegistry';
import { safeArea } from '../service/SafeAreaController';
import { CommonConstants } from '../common/constants/CommonConstants';
import { ResponsiveContent } from './ResponsiveContent';
import { WeiboPostCard } from './WeiboPostCard';
import { AppIcon } from './AppIcon';
import { gripSensor } from '../service/GripSensor';
import { GlassIconButton } from '../common/components/GlassIconButton';
import { AppVirtualPagedList } from '../common/components/AppVirtualPagedList';
import { ListItemKeys } from '../service/ListItemKeys';

@ComponentV2
export struct HomeTabView {
  @Param navPathStack: NavPathStack = new NavPathStack();
  @Local showBackToTop: boolean = false;
  @Local viewportHeightVp: number = 0;
  @Local statusHeightVp: number = 0;
  @Local singlePostHeightVp: number = 0;

  aboutToAppear(): void {
    if (feedViewModel.state === LoadState.IDLE) {
      feedViewModel.refresh();
    }
  }

  private login(): void {
    this.navPathStack.pushPath(new NavPathInfo(RouterConstants.PAGE_LOGIN, ''));
  }

  private updateBackToTopVisibility(): void {
    const shouldShow: boolean =
      scrollers.home.currentOffset().yOffset >= CommonConstants.BACK_TO_TOP_SHOW_OFFSET_VP;
    if (this.showBackToTop !== shouldShow) {
      this.showBackToTop = shouldShow;
    }
  }

  private scrollToTop(): void {
    scrollers.home.scrollToIndex(0, true, ScrollAlign.START);
  }

  @Builder
  statusContent() {
    if (feedViewModel.state === LoadState.LOADING) {
      Column({ space: $r('app.float.space_m') }) {
        LoadingProgress().width($r('app.float.progress_size')).height($r('app.float.progress_size'))
        Text($r('app.string.loading'))
      }.width('100%')
    } else if (feedViewModel.state === LoadState.ERROR) {
      Column({ space: $r('app.float.space_m') }) {
        if (feedViewModel.authRequired) {
          Text($r('app.string.error_login_required')).fontColor($r('app.color.hm_error'))
        } else if (feedViewModel.posts.length > 0) {
          Text($r('app.string.refresh_failed_showing_previous')).fontColor($r('app.color.hm_error'))
        } else if (feedViewModel.errorMessage.length > 0) {
          Text(feedViewModel.errorMessage).fontColor($r('app.color.hm_error'))
        } else {
          Text($r('app.string.error_api_unavailable')).fontColor($r('app.color.hm_error'))
        }
        if (feedViewModel.authRequired) {
          Button($r('app.string.action_login')).onClick(() => this.login())
        }
        Button($r('app.string.action_retry')).buttonStyle(ButtonStyleMode.TEXTUAL)
          .onClick(() => feedViewModel.refresh())
      }.width('100%')
    } else if (feedViewModel.state === LoadState.EMPTY) {
      Text($r('app.string.empty_feed'))
        .fontColor($r('app.color.hm_text_secondary'))
        .width('100%')
    }
  }

  @Builder
  private listLeadingContent() {
    ListItem() {
      Column({ space: $r('app.float.space_m') }) {
        Row().height(safeArea.contentTopInsetVp).margin({ bottom: $r('app.float.space_xs') })
        this.statusContent()
      }.width('100%')
    }
    .onAreaChange((_oldArea: Area, newArea: Area) => this.statusHeightVp = Number(newArea.height))
  }

  @Builder
  private postItem(index: number, scrolling: boolean, key: string) {
    this.renderPost(ListItemKeys.postAtKey(feedViewModel.posts, index, key), scrolling)
  }

  @Builder
  private renderPost(post: WeiboPost | undefined, scrolling: boolean) {
    if (post) {
      WeiboPostCard({
        post: post,
        navPathStack: this.navPathStack,
        scrolling: scrolling
      })
        .margin({ bottom: $r('app.float.space_m') })
        .onAreaChange((_oldArea: Area, newArea: Area) => this.singlePostHeightVp = Number(newArea.height))
    }
  }

  @Builder
  private listTrailingContent() {
    if (feedViewModel.posts.length === 0) {
      ListItem() { Row().height(CommonConstants.shortContentScrollDistance(this.viewportHeightVp)) }
    }
    if (feedViewModel.loadingMore) {
      ListItem() {
        Row({ space: $r('app.float.space_s') }) {
          LoadingProgress()
            .width($r('app.float.progress_size'))
            .height($r('app.float.progress_size'))
          Text($r('app.string.loading_more'))
            .fontColor($r('app.color.hm_text_secondary'))
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
      }
    } else if (feedViewModel.loadMoreFailed || feedViewModel.loadMoreAuthRequired) {
      ListItem() {
        Column({ space: $r('app.float.space_s') }) {
          Text(feedViewModel.loadMoreAuthRequired
            ? $r('app.string.error_login_required')
            : (feedViewModel.loadMoreErrorMessage.length > 0
              ? feedViewModel.loadMoreErrorMessage : $r('app.string.error_api_unavailable')))
            .fontColor($r('app.color.hm_error'))
            .textAlign(TextAlign.Center)
          if (feedViewModel.loadMoreAuthRequired) {
            Button($r('app.string.action_login')).onClick(() => this.login())
          }
          Button($r('app.string.action_retry'))
            .buttonStyle(ButtonStyleMode.TEXTUAL)
            .onClick(() => feedViewModel.loadMore())
        }.width('100%').padding($r('app.float.space_m'))
      }
    }
  }

  build() {
    ResponsiveContent() {
      Stack({ alignContent: gripSensor.bottomAlign }) {
        Refresh({ refreshing: feedViewModel.refreshing, promptText: $r('app.string.pull_to_refresh') }) {
          AppVirtualPagedList({
            itemKeys: ListItemKeys.posts(feedViewModel.posts),
            scroller: scrollers.home,
            cachedCount: CommonConstants.POST_LIST_CACHED_COUNT,
            prefetchDistance: CommonConstants.AUTO_LOAD_MORE_THRESHOLD,
            hasMore: feedViewModel.hasMore,
            loadingMore: feedViewModel.loadingMore,
            loadMoreBlocked: feedViewModel.loadMoreFailed || feedViewModel.loadMoreAuthRequired,
            springEdgeEffect: true,
            contentEndOffset: Math.max(deviceService.wide ? 0 : safeArea.contentBottomInsetVp,
            feedViewModel.posts.length <= 1
              ? CommonConstants.shortContentEndOffset(this.viewportHeightVp,
                this.statusHeightVp + (feedViewModel.posts.length === 1 ? this.singlePostHeightVp :
                  CommonConstants.shortContentScrollDistance(this.viewportHeightVp))) : 0),
            leadingContent: this.listLeadingContent.bind(this),
            itemContent: this.postItem.bind(this),
            trailingContent: this.listTrailingContent.bind(this),
            onLoadMore: () => feedViewModel.loadMore(),
            onScrollingChanged: (_scrolling: boolean) => this.updateBackToTopVisibility(),
            onViewportHeightChanged: (heightVp: number) => this.viewportHeightVp = heightVp
          })
        }
        .width('100%').height('100%')
        .onRefreshing(() => feedViewModel.refresh())

        if (this.showBackToTop) {
          GlassIconButton({
            icon: $r('sys.symbol.chevron_up'),
            label: $r('app.string.action_back_to_top'),
            controlId: 'home_back_to_top',
            onTap: () => this.scrollToTop()
          })
            .margin({
              left: $r('app.float.space_l'),
              right: $r('app.float.space_l'),
              bottom: deviceService.wide ? $r('app.float.space_l') : safeArea.contentBottomInsetVp
            })
        }
      }
      .width('100%')
      .height('100%')
    }
  }
}
