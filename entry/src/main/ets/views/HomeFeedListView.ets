import { AppMenu } from '../common/components/AppMenu';
import { MenuItemSpec, MenuSpec } from '../common/components/MenuSpec';
import { MaterialController } from '../service/MaterialController';
import { appSettings } from '../model/AppSettings';
import { readingStore } from '../service/ReadingStore';
import { FailurePresentation } from '../service/FailurePresentation';
import { AppIconButton } from '../common/components/AppIconButton';
import { AppIconName } from '../common/constants/AppIconName';
import { AppTextStyle, AppTextRole } from '../common/styles/AppVisualStyles';
import { FeedKind, LoadState, LoginRouteParam, WeiboPost } from '../model/WeiboModels';
import { authViewModel } from '../viewmodel/AuthViewModel';
import { RouterConstants } from '../common/constants/RouterConstants';
import { feedViewModel, FeedTimelineState } from '../viewmodel/FeedViewModel';
import { deviceService } from '../service/DeviceService';
import { scrollers } from '../service/ScrollerRegistry';
import { safeArea } from '../service/SafeAreaController';
import { CommonConstants } from '../common/constants/CommonConstants';
import { ResponsiveContent } from './ResponsiveContent';
import { WeiboPostCard } from './WeiboPostCard';
import { gripSensor } from '../service/GripSensor';
import { GlassIconButton } from '../common/components/GlassIconButton';
import { AppVirtualPagedList } from '../common/components/AppVirtualPagedList';
import { ListItemKeys } from '../service/ListItemKeys';

@ComponentV2
export struct HomeFeedListView {
  @Param navPathStack: NavPathStack = new NavPathStack();
  @Param feedKind: FeedKind = FeedKind.HOT;
  @Param timeline: FeedTimelineState = new FeedTimelineState();
  @Param active: boolean = false;
  private positionRestored: boolean = false;
  private appliedResetSequence: number = -1;
  @Local showBackToTop: boolean = false;
  @Local viewportHeightVp: number = 0;
  @Local statusHeightVp: number = 0;
  @Local singlePostHeightVp: number = 0;

  @Computed
  get visiblePosts(): WeiboPost[] {
    const authors = this.feedKind === FeedKind.FOLLOWING ? readingStore.selectedAuthors() : undefined;
    return !authors && readingStore.data.rules.length === 0 ? this.timeline.posts :
      this.timeline.posts.filter((post: WeiboPost): boolean =>
        (!authors || authors.includes(post.user.id)) && readingStore.visible(post));
  }

  @Computed
  get visibleKeys(): string[] { return ListItemKeys.posts(this.visiblePosts); }

  @Computed
  get newCount(): number {
    return this.timeline.previousHead ? Math.max(0, this.visibleKeys.indexOf(this.timeline.previousHead)) : 0;
  }

  @Computed
  get anchorIndex(): number {
    return this.timeline.previousAnchor ? this.visibleKeys.indexOf(this.timeline.previousAnchor) : -1;
  }

  aboutToAppear(): void {
    this.synchronizeTimeline();
  }

  @Monitor('active', 'timeline.resetSequence')
  onTimelineChanged(): void {
    this.synchronizeTimeline();
  }

  private listScroller(): Scroller {
    return scrollers.homeFor(this.feedKind);
  }

  private synchronizeTimeline(): void {
    if (this.appliedResetSequence !== this.timeline.resetSequence) {
      this.positionRestored = false;
      this.showBackToTop = false;
    }
    if (this.active && feedViewModel.kind === this.feedKind) {
      feedViewModel.ensureLoaded(this.feedKind);
      this.restoreScrollPosition();
    }
  }

  private restoreScrollPosition(): void {
    if (!this.active || this.positionRestored || this.viewportHeightVp <= 0) {
      return;
    }
    this.positionRestored = true;
    this.appliedResetSequence = this.timeline.resetSequence;
    this.listScroller().scrollTo({ xOffset: 0, yOffset: this.timeline.scrollOffsetVp, animation: false });
    this.updateBackToTopVisibility(this.timeline.scrollOffsetVp);
  }

  private recordScrollOffset(offsetVp: number): void {
    if (!this.active || !this.positionRestored || this.appliedResetSequence !== this.timeline.resetSequence) {
      return;
    }
    feedViewModel.rememberScrollOffset(this.feedKind, offsetVp);
    this.updateBackToTopVisibility(offsetVp);
  }

  private login(guestMode: boolean = false): void {
    const kind: FeedKind = this.feedKind;
    this.navPathStack.pushPath(new NavPathInfo(RouterConstants.PAGE_LOGIN, new LoginRouteParam(guestMode),
      (info: PopInfo): void => {
        if (info.result !== undefined) { feedViewModel.refresh(kind); }
      }));
  }

  private updateBackToTopVisibility(offsetVp: number): void {
    const shouldShow: boolean = offsetVp >= CommonConstants.BACK_TO_TOP_SHOW_OFFSET_VP;
    if (this.showBackToTop !== shouldShow) {
      this.showBackToTop = shouldShow;
    }
  }

  private scrollToTop(): void {
    this.listScroller().scrollToIndex(0, true, ScrollAlign.START);
  }

  private paginationErrorMessage(): ResourceStr {
    if (this.timeline.loadMoreAuthRequired && this.feedKind === FeedKind.HOT && !authViewModel.loggedIn) {
      return $r('app.string.guest_pagination_limited');
    }
    const failure = this.timeline.loadMoreFailure;
    return failure === undefined ? $r('app.string.pagination_load_failed') : FailurePresentation.message(failure);
  }

  @Builder
  private guestAccess() {
    if (this.feedKind === FeedKind.HOT && !authViewModel.loggedIn && !authViewModel.addingAccount) {
      Text($r('app.string.guest_browsing_offer'))
        .attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
        .fontColor($r('app.color.hm_text_secondary'))
      Button($r('app.string.guest_browsing_title')).fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
        .type(ButtonType.Normal).borderRadius($r('app.float.radius_control'))
        .padding({ left: $r('app.float.space_16'), right: $r('app.float.space_16'),
          top: $r('app.float.space_8'), bottom: $r('app.float.space_8') })
        .constraintSize({ minHeight: $r('app.float.control_min_height') })
        .onClick((): void => this.login(true))
    }
  }

  @Builder
  private placeholderLine(span: string) {
    Row().width(span).height($r('app.float.space_12'))
      .borderRadius($r('app.float.radius_control')).backgroundColor($r('app.color.hm_media_placeholder'))
  }

  @Builder
  statusContent() {
    if (this.timeline.state === LoadState.LOADING && this.timeline.posts.length === 0) {
      Column({ space: $r('app.float.space_12') }) {
        Row({ space: $r('app.float.space_12') }) {
          Row().width($r('app.float.avatar_list_size')).height($r('app.float.avatar_list_size'))
            .borderRadius('50%').backgroundColor($r('app.color.hm_media_placeholder'))
          this.placeholderLine('40%')
        }.width('100%')
        this.placeholderLine('100%')
        this.placeholderLine('86%')
        this.placeholderLine('65%')
      }.width('100%').alignItems(HorizontalAlign.Start).padding($r('app.float.list_card_padding'))
      .backgroundColor($r('app.color.hm_card_background')).borderRadius($r('app.float.radius_content_card'))
      .accessibilityGroup(true).accessibilityText($r('app.string.loading'))
    } else if (this.timeline.state === LoadState.ERROR) {
      Column({ space: $r('app.float.space_12') }) {
        if (this.timeline.authRequired) {
          Text(this.feedKind === FeedKind.HOT && !authViewModel.loggedIn ?
            $r('app.string.guest_browsing_required') : $r('app.string.error_login_required'))
            .attributeModifier(new AppTextStyle(AppTextRole.BODY)).fontColor($r('app.color.hm_error'))
        } else if (this.timeline.posts.length > 0) {
          Text($r('app.string.refresh_failed_showing_previous')).attributeModifier(new AppTextStyle(AppTextRole.BODY)).fontColor($r('app.color.hm_error'))
        } else if (this.timeline.errorMessage.length > 0) {
          Text(this.timeline.errorMessage).attributeModifier(new AppTextStyle(AppTextRole.BODY)).fontColor($r('app.color.hm_error'))
        } else {
          Text($r('app.string.error_api_unavailable')).attributeModifier(new AppTextStyle(AppTextRole.BODY)).fontColor($r('app.color.hm_error'))
        }
        this.guestAccess()
        if (readingStore.hasSavedPosts()) {
          Button($r('app.string.reading_show'))
            .buttonStyle(ButtonStyleMode.TEXTUAL)
            .onClick((): void => { this.navPathStack.pushPath(new NavPathInfo(RouterConstants.PAGE_OFFLINE, '')); })
        }
        Row({ space: $r('app.float.space_12') }) {
          if (this.timeline.authRequired) {
            AppIconButton({ icon: AppIconName.LOGIN, label: $r('app.string.action_login'),
              controlId: 'home_error_login', onTap: (): void => this.login() })
          }
          AppIconButton({ icon: AppIconName.REFRESH, label: $r('app.string.action_retry'),
            controlId: 'home_error_retry', onTap: (): void => { feedViewModel.refresh(this.feedKind); } })
        }.width('100%').justifyContent(FlexAlign.Center)
      }.width('100%')
    } else if (this.timeline.state === LoadState.EMPTY) {
      Text($r('app.string.empty_feed')).attributeModifier(new AppTextStyle(AppTextRole.BODY))
        .fontColor($r('app.color.hm_text_secondary'))
        .width('100%')
    }
  }

  private filterOption(key: string, label: ResourceStr, name: string, focus: boolean): MenuItemSpec {
    const revision = readingStore.accountRevision;
    const option = new MenuItemSpec(key, label, (): void => {
      if (readingStore.accountRevision === revision) { readingStore.selectGroup(name, focus); }
    });
    return readingStore.focusOnly === focus && readingStore.activeGroup === name ? option.markSelected() : option;
  }

  private filterOptions(): MenuSpec {
    const options: MenuItemSpec[] = [this.filterOption('all', $r('app.string.focus_all'), '', false)];
    if (readingStore.data.focus.length > 0) {
      options.push(this.filterOption('focus', $r('app.string.focus_only'), '', true));
    }
    for (const group of readingStore.data.groups) {
      options.push(this.filterOption('group-' + group.name, $r('app.string.group_count', group.name, group.authors.length),
        group.name, false));
    }
    return MenuSpec.fromItems(options);
  }

  @Builder
  groupMenu() {
    AppMenu(this.filterOptions())
  }

  private dismissReadingNotice(): void {
    this.timeline.previousAnchor = '';
    this.timeline.previousHead = '';
  }

  @Builder
  private readingNotice() {
    Row({ space: $r('app.float.space_8') }) {
      Column({ space: $r('app.float.space_4') }) {
        if (this.newCount > 0) {
          Text($r('app.string.feed_new_count', this.newCount))
            .attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
            .fontColor($r('app.color.hm_text_secondary'))
        }
        if (this.anchorIndex > 0) {
          Button($r('app.string.feed_resume'))
            .buttonStyle(ButtonStyleMode.TEXTUAL)
            .labelStyle({ maxLines: 2 })
            .padding(0)
            .constraintSize({ minHeight: $r('app.float.control_min_height') })
            .id('feed_resume')
            .onClick((): void => {
              const index = this.anchorIndex;
              if (!this.active || index <= 0) { return; }
              this.listScroller().scrollToIndex(index + 1, true, ScrollAlign.START);
              this.dismissReadingNotice();
            })
        }
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)
      AppIconButton({ icon: AppIconName.CLOSE_CIRCLE, label: $r('app.string.feed_dismiss_notice'),
        controlId: 'feed_dismiss_notice', onTap: (): void => this.dismissReadingNotice() })
    }
    .width('100%')
    .padding({ left: $r('app.float.space_12'), right: $r('app.float.space_8'),
      top: $r('app.float.space_8'), bottom: $r('app.float.space_8') })
    .backgroundColor($r('app.color.hm_card_background'))
    .borderRadius($r('app.float.radius_media'))
  }

  @Builder
  private listLeadingContent() {
    ListItem() {
      Column({ space: $r('app.float.space_12') }) {
        Row().height(safeArea.contentTopInsetVp).margin({ bottom: $r('app.float.space_4') })
        if (this.feedKind === FeedKind.FOLLOWING && readingStore.data.groups.length > 0) {
          Button(readingStore.activeGroup ? $r('app.string.group_selected', readingStore.activeGroup) :
            (readingStore.focusOnly ? $r('app.string.focus_only') : $r('app.string.group_choose')))
            .buttonStyle(ButtonStyleMode.TEXTUAL)
            .bindMenu(this.groupMenu(), MaterialController.menuOptions(appSettings.immersiveOn))
        } else if (this.feedKind === FeedKind.FOLLOWING && readingStore.data.focus.length > 0) {
          Button(readingStore.focusOnly ? $r('app.string.focus_all') : $r('app.string.focus_only'))
            .buttonStyle(ButtonStyleMode.TEXTUAL)
            .onClick((): void => { readingStore.selectGroup('', !readingStore.focusOnly); })
        }
        this.statusContent()
        if (this.timeline.state === LoadState.READY && (this.newCount > 0 || this.anchorIndex > 0)) {
          this.readingNotice()
        }
        if (this.visiblePosts.length === 0 && this.timeline.posts.length > 0) {
          Text($r('app.string.filter_empty')).attributeModifier(new AppTextStyle(AppTextRole.BODY))
            .fontColor($r('app.color.hm_text_secondary'))
          if (this.timeline.hasMore && !this.timeline.loadingMore && !this.timeline.loadMoreFailed) {
            Button($r('app.string.reading_more')).onClick((): void => { feedViewModel.loadMore(this.feedKind); })
          }
        }
      }.width('100%')
    }
    .onAreaChange((_oldArea: Area, newArea: Area) => this.statusHeightVp = Number(newArea.height))
  }

  @Builder
  private postItem(item: RepeatItem<string>, scrolling: boolean) {
    this.renderPost(ListItemKeys.postAtKey(this.visiblePosts, item.index, item.item), scrolling)
  }

  @Builder
  private renderPost(post: WeiboPost | undefined, scrolling: boolean) {
    if (post) {
      WeiboPostCard({
        post: post,
        navPathStack: this.navPathStack,
        scrolling: scrolling
      })
        .margin({ bottom: $r('app.float.space_12') })
        .onAreaChange((_oldArea: Area, newArea: Area) => {
          if (this.visiblePosts.length === 1) { this.singlePostHeightVp = Number(newArea.height); }
        })
    }
  }

  @Builder
  private listTrailingContent() {
    if (this.timeline.posts.length === 0) {
      ListItem() { Row().height(CommonConstants.shortContentScrollDistance(this.viewportHeightVp)) }
    }
    if (this.timeline.loadingMore) {
      ListItem() {
        Row({ space: $r('app.float.space_8') }) {
          LoadingProgress()
            .width($r('app.float.progress_size'))
            .height($r('app.float.progress_size'))
          Text($r('app.string.loading_more')).attributeModifier(new AppTextStyle(AppTextRole.BODY))
            .fontColor($r('app.color.hm_text_secondary'))
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
      }
    } else if (this.timeline.loadMoreFailed || this.timeline.loadMoreAuthRequired) {
      ListItem() {
        Column({ space: $r('app.float.space_8') }) {
          Text(this.paginationErrorMessage()).attributeModifier(new AppTextStyle(AppTextRole.BODY))
            .fontColor($r('app.color.hm_error'))
            .textAlign(TextAlign.Center)
          if (this.timeline.loadMoreAuthRequired) {
            this.guestAccess()
          }
          Row({ space: $r('app.float.space_12') }) {
            if (this.timeline.loadMoreAuthRequired) {
              AppIconButton({ icon: AppIconName.LOGIN, label: $r('app.string.action_login'),
                controlId: 'home_more_login', onTap: (): void => { this.login(); } })
            }
            AppIconButton({ icon: AppIconName.REFRESH, label: $r('app.string.action_retry'),
              controlId: 'home_more_retry', onTap: (): void => { feedViewModel.loadMore(this.feedKind); } })
          }.width('100%').justifyContent(FlexAlign.Center)
        }.width('100%').padding($r('app.float.space_12'))
      }
    }
  }

  build() {
    ResponsiveContent() {
      Stack({ alignContent: gripSensor.bottomAlign }) {
        Refresh({ refreshing: this.timeline.refreshing, promptText: $r('app.string.pull_to_refresh') }) {
          AppVirtualPagedList({
            itemKeys: this.visibleKeys,
            scroller: this.listScroller(),
            cachedCount: CommonConstants.POST_LIST_CACHED_COUNT,
            reuseItems: false,
            prefetchDistance: CommonConstants.AUTO_LOAD_MORE_THRESHOLD,
            hasMore: this.active && this.timeline.hasMore,
            loadingMore: this.timeline.loadingMore,
            loadMoreBlocked: this.visiblePosts.length === 0 || !this.active || this.timeline.loadMoreFailed || this.timeline.loadMoreAuthRequired,
            springEdgeEffect: true,
            contentEndOffset: Math.max(deviceService.wide ? 0 : safeArea.contentBottomInsetVp,
            this.visiblePosts.length <= 1
              ? CommonConstants.shortContentEndOffset(this.viewportHeightVp,
                this.statusHeightVp + (this.visiblePosts.length === 1 ? this.singlePostHeightVp :
                  CommonConstants.shortContentScrollDistance(this.viewportHeightVp))) : 0),
            leadingContent: this.listLeadingContent.bind(this),
            itemContent: this.postItem.bind(this),
            trailingContent: this.listTrailingContent.bind(this),
            onFirstVisible: (index: number): void => {
              if (this.active && this.timeline.state === LoadState.READY) {
                this.timeline.firstVisible = ListItemKeys.feedAnchor(this.visibleKeys, index, this.timeline.firstVisible);
              }
            },
            onLoadMore: () => feedViewModel.loadMore(this.feedKind),
            onScrollOffsetChanged: (offsetVp: number) => this.recordScrollOffset(offsetVp),
            onViewportHeightChanged: (heightVp: number) => {
              this.viewportHeightVp = heightVp;
              this.restoreScrollPosition();
            }
          })
        }
        .width('100%').height('100%')
        .onRefreshing(() => feedViewModel.refresh(this.feedKind))

        if (this.showBackToTop) {
          GlassIconButton({
            icon: AppIconName.UP,
            label: $r('app.string.action_back_to_top'),
            controlId: this.feedKind === FeedKind.HOT ? 'home_hot_back_to_top' : 'home_following_back_to_top',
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
