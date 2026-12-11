import { AppIconName } from '../common/constants/AppIconName';
import { searchHistory } from '../service/SearchHistoryStore';
import { RouterConstants } from '../common/constants/RouterConstants';
import { SearchKind } from '../model/WeiboModels';
import { SocialUserRow } from './SocialUserRow';
import { AppTextStyle, AppTextRole } from '../common/styles/AppVisualStyles';
import { LoadState, WeiboPost, WeiboUser } from '../model/WeiboModels';
import { searchViewModel } from '../viewmodel/SearchViewModel';
import { scrollers } from '../service/ScrollerRegistry';
import { safeArea } from '../service/SafeAreaController';
import { deviceService } from '../service/DeviceService';
import { CommonConstants } from '../common/constants/CommonConstants';
import { ResponsiveContent } from './ResponsiveContent';
import { WeiboPostCard } from './WeiboPostCard';
import { gripSensor } from '../service/GripSensor';
import { GlassIconButton } from '../common/components/GlassIconButton';
import { AppVirtualPagedList } from '../common/components/AppVirtualPagedList';
import { ListItemKeys } from '../service/ListItemKeys';

@ComponentV2
export struct SearchTabView {
  @Param navPathStack: NavPathStack = new NavPathStack();
  @Local showBackToTop: boolean = false;
  @Local viewportHeightVp: number = 0;
  @Local controlsHeightVp: number = 0;
  @Local singlePostHeightVp: number = 0;

  private updateBackToTopVisibility(): void {
    const shouldShow: boolean =
      scrollers.search.currentOffset().yOffset >= CommonConstants.BACK_TO_TOP_SHOW_OFFSET_VP;
    if (this.showBackToTop !== shouldShow) {
      this.showBackToTop = shouldShow;
    }
  }

  private scrollToTop(): void {
    scrollers.search.scrollToIndex(0, true, ScrollAlign.START);
  }

  @Builder
  private listLeadingContent() {
    ListItem() {
      Column() {
        Row().height(safeArea.contentTopInsetVp)
        Row().height($r('app.float.search_title_segment_height'))
          .margin({ bottom: $r('app.float.space_16') })
        if (searchViewModel.state === LoadState.IDLE) {
          Text($r('app.string.search_start_hint')).attributeModifier(new AppTextStyle(AppTextRole.BODY))
            .fontColor($r('app.color.hm_text_secondary')).width('100%')
          Button($r('app.string.hot_search_title')).fontSize($r('app.float.type_body_size'))
            .constraintSize({ minHeight: $r('app.float.control_min_height') }).buttonStyle(ButtonStyleMode.TEXTUAL)
            .onClick(() => this.navPathStack.pushPath(new NavPathInfo(RouterConstants.PAGE_HOT_SEARCH, '')))
          if (searchHistory.items.length > 0) {
            Row() {
              Text($r('app.string.search_history_title')).attributeModifier(new AppTextStyle(AppTextRole.SECTION)).layoutWeight(1)
              Button($r('app.string.search_history_clear')).fontSize($r('app.float.type_body_size'))
                .constraintSize({ minHeight: $r('app.float.control_min_height') }).buttonStyle(ButtonStyleMode.TEXTUAL)
                .onClick(() => searchHistory.clear())
            }.width('100%')
            ForEach(searchHistory.items, (keyword: string) => {
              Row() {
                Button(keyword).fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
                  .constraintSize({ minHeight: $r('app.float.control_min_height') }).buttonStyle(ButtonStyleMode.TEXTUAL)
                  .layoutWeight(1).onClick((): void => { searchViewModel.query = keyword; searchViewModel.search(keyword); })
                Button($r('app.string.search_history_remove')).fontSize($r('app.float.type_body_size'))
                  .constraintSize({ minHeight: $r('app.float.control_min_height') }).buttonStyle(ButtonStyleMode.TEXTUAL)
                  .onClick(() => searchHistory.remove(keyword))
              }.width('100%')
            }, (keyword: string): string => keyword)
          }
          if (searchHistory.saveFailed) {
            Text($r('app.string.search_history_failed')).attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
              .fontColor($r('app.color.hm_error'))
          }
        }
        if (searchViewModel.state === LoadState.LOADING) {
          Row({ space: $r('app.float.space_8') }) {
            LoadingProgress().width($r('app.float.progress_size')).height($r('app.float.progress_size'))
            Text(searchViewModel.showingPreviousResults
              ? $r('app.string.search_showing_previous') : $r('app.string.loading')).attributeModifier(new AppTextStyle(AppTextRole.BODY))
              .fontColor($r('app.color.hm_text_secondary'))
          }
        } else if (searchViewModel.state === LoadState.EMPTY) {
          Column({ space: $r('app.float.space_8') }) {
            Text($r('app.string.empty_search')).attributeModifier(new AppTextStyle(AppTextRole.BODY)).fontColor($r('app.color.hm_text_secondary')).width('100%')
            if (searchViewModel.manualMoreRequired) {
              Button($r('app.string.search_continue_topic')).fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
                .type(ButtonType.Normal).borderRadius($r('app.float.radius_control'))
                .padding({ left: $r('app.float.space_16'), right: $r('app.float.space_16'),
                  top: $r('app.float.space_8'), bottom: $r('app.float.space_8') })
                .buttonStyle(ButtonStyleMode.TEXTUAL)
                .onClick(() => searchViewModel.continueFilteredSearch())
              .constraintSize({ minHeight: $r('app.float.control_min_height') })
            }
          }.width('100%')
        } else if (searchViewModel.state === LoadState.ERROR) {
          if (searchViewModel.errorMessage.length > 0) {
            Text(searchViewModel.errorMessage).attributeModifier(new AppTextStyle(AppTextRole.BODY)).fontColor($r('app.color.hm_error')).width('100%')
          } else {
            Text($r('app.string.error_api_unavailable')).attributeModifier(new AppTextStyle(AppTextRole.BODY)).fontColor($r('app.color.hm_error')).width('100%')
          }
          if (searchViewModel.showingPreviousResults) {
            Text($r('app.string.search_previous_results')).attributeModifier(new AppTextStyle(AppTextRole.BODY))
              .fontColor($r('app.color.hm_text_secondary'))
              .width('100%')
          }
          Button($r('app.string.action_retry')).fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
            .type(ButtonType.Normal).borderRadius($r('app.float.radius_control'))
            .padding({ left: $r('app.float.space_16'), right: $r('app.float.space_16'),
              top: $r('app.float.space_8'), bottom: $r('app.float.space_8') })
            .buttonStyle(ButtonStyleMode.TEXTUAL)
            .onClick(() => searchViewModel.search(searchViewModel.keyword))
          .constraintSize({ minHeight: $r('app.float.control_min_height') })
        }
      }.width('100%')
    }
    .onAreaChange((_oldArea: Area, newArea: Area) => this.controlsHeightVp = Number(newArea.height))
  }

  @Builder
  private postItem(index: number, scrolling: boolean, key: string) {
    if (searchViewModel.kind === SearchKind.USERS) {
      this.renderUser(ListItemKeys.userAtKey(searchViewModel.users, index, key))
    } else {
      this.renderPost(ListItemKeys.postAtKey(searchViewModel.posts, index, key), scrolling)
    }
  }

  @Builder
  private renderUser(user: WeiboUser | undefined) {
    if (user !== undefined) { SocialUserRow({ user: user, navPathStack: this.navPathStack }) }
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
    if (searchViewModel.posts.length === 0) {
      ListItem() { Row().height(CommonConstants.shortContentScrollDistance(this.viewportHeightVp)) }
    }
    if (searchViewModel.loadingMore) {
      ListItem() {
        Row({ space: $r('app.float.space_8') }) {
          LoadingProgress().width($r('app.float.progress_size')).height($r('app.float.progress_size'))
          Text($r('app.string.loading_more')).attributeModifier(new AppTextStyle(AppTextRole.BODY)).fontColor($r('app.color.hm_text_secondary'))
        }.width('100%').justifyContent(FlexAlign.Center)
      }
    } else if (searchViewModel.loadMoreFailed) {
      ListItem() {
        Column({ space: $r('app.float.space_8') }) {
          Text(searchViewModel.loadMoreErrorMessage.length > 0
            ? searchViewModel.loadMoreErrorMessage : $r('app.string.error_api_unavailable')).attributeModifier(new AppTextStyle(AppTextRole.BODY))
            .fontColor($r('app.color.hm_error'))
            .textAlign(TextAlign.Center)
          Button($r('app.string.action_retry')).fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
            .type(ButtonType.Normal).borderRadius($r('app.float.radius_control'))
            .padding({ left: $r('app.float.space_16'), right: $r('app.float.space_16'),
              top: $r('app.float.space_8'), bottom: $r('app.float.space_8') }).buttonStyle(ButtonStyleMode.TEXTUAL)
            .onClick(() => searchViewModel.loadMore())
          .constraintSize({ minHeight: $r('app.float.control_min_height') })
        }.width('100%').padding($r('app.float.space_12'))
      }
    } else if (searchViewModel.manualMoreRequired && searchViewModel.posts.length > 0) {
      ListItem() {
        Button($r('app.string.search_continue_topic')).fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
          .type(ButtonType.Normal).borderRadius($r('app.float.radius_control'))
          .padding({ left: $r('app.float.space_16'), right: $r('app.float.space_16'),
            top: $r('app.float.space_8'), bottom: $r('app.float.space_8') })
          .buttonStyle(ButtonStyleMode.TEXTUAL)
          .width('100%')
          .onClick(() => searchViewModel.continueFilteredSearch())
        .constraintSize({ minHeight: $r('app.float.control_min_height') })
      }
    }
  }

  build() {
    ResponsiveContent() {
      Stack({ alignContent: gripSensor.bottomAlign }) {
        AppVirtualPagedList({
          itemKeys: searchViewModel.kind === SearchKind.USERS ? ListItemKeys.users(searchViewModel.users) : ListItemKeys.posts(searchViewModel.posts),
          scroller: scrollers.search,
          cachedCount: CommonConstants.POST_LIST_CACHED_COUNT,
          prefetchDistance: CommonConstants.AUTO_LOAD_MORE_THRESHOLD,
          hasMore: searchViewModel.hasMore && !searchViewModel.manualMoreRequired,
          loadingMore: searchViewModel.loadingMore,
          loadMoreBlocked: searchViewModel.loadMoreFailed,
          contentEndOffset: Math.max(deviceService.wide ? 0 : safeArea.contentBottomInsetVp,
          searchViewModel.posts.length <= 1
            ? CommonConstants.shortContentEndOffset(this.viewportHeightVp,
              this.controlsHeightVp + (searchViewModel.posts.length === 1 ? this.singlePostHeightVp :
                CommonConstants.shortContentScrollDistance(this.viewportHeightVp))) : 0),
          leadingContent: this.listLeadingContent.bind(this),
          itemContent: this.postItem.bind(this),
          trailingContent: this.listTrailingContent.bind(this),
          onLoadMore: () => searchViewModel.loadMore(),
          onScrollingChanged: (_scrolling: boolean) => this.updateBackToTopVisibility(),
          onViewportHeightChanged: (heightVp: number) => this.viewportHeightVp = heightVp
        })

        if (this.showBackToTop) {
          GlassIconButton({
            icon: AppIconName.UP,
            label: $r('app.string.action_back_to_top'),
            controlId: 'search_back_to_top',
            onTap: () => this.scrollToTop()
          })
            .margin({
              left: $r('app.float.space_16'),
              right: $r('app.float.space_16'),
              bottom: deviceService.wide ? $r('app.float.space_16') : safeArea.contentBottomInsetVp
            })
        }
      }
      .width('100%')
      .height('100%')
    }
  }
}
