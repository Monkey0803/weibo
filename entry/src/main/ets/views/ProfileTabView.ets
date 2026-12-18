import { LoadRecovery } from './LoadRecovery';
import { PostCategory, PostFilter } from '../service/PostFilter';
import { PostCategoryBar } from './PostCategoryBar';
import { AppIconButton } from '../common/components/AppIconButton';
import { AppActionLabel } from '../common/components/AppActionLabel';
import { AppIconName } from '../common/constants/AppIconName';
import { AppIcon } from '../common/components/AppIcon';
import { SocialRichText } from '../common/components/SocialRichText';
import { appTypographyMetrics } from '../common/styles/AppTypographyMetrics';
import { AppTextStyle, AppTextRole, AppCardStyle } from '../common/styles/AppVisualStyles';
import { authViewModel } from '../viewmodel/AuthViewModel';
import { profileTabViewModel } from '../viewmodel/ProfileViewModel';
import { RouterConstants } from '../common/constants/RouterConstants';
import { safeArea } from '../service/SafeAreaController';
import { scrollers } from '../service/ScrollerRegistry';
import { deviceService } from '../service/DeviceService';
import { ResponsiveContent } from './ResponsiveContent';
import { ProfileContent } from './ProfileContent';
import { gripSensor } from '../service/GripSensor';
import { CommonConstants } from '../common/constants/CommonConstants';
import { GlassIconButton } from '../common/components/GlassIconButton';
import { LoadState, WeiboPost } from '../model/WeiboModels';
import { postInteractionViewModel } from '../viewmodel/PostInteractionViewModel';
import { notificationService } from '../service/NotificationService';
import { ThemeColorController } from '../service/ThemeColorController';
import { AppVirtualPagedList } from '../common/components/AppVirtualPagedList';
import { ListItemKeys } from '../service/ListItemKeys';
import { WeiboPostCard } from './WeiboPostCard';
import { socialRichTextCache } from '../service/SocialRichTextCache';

@ComponentV2
export struct ProfileTabView {
  @Param navPathStack: NavPathStack = new NavPathStack();
  @Local showBackToTop: boolean = false;
  @Local category: PostCategory = PostCategory.ALL;
  @Local viewportHeightVp: number = 0;
  @Local mainHeightVp: number = 0;
  @Local footerHeightVp: number = 0;
  @Local statsHeightVp: number = 0;
  @Local profileRefreshing: boolean = false;
  async aboutToAppear(): Promise<void> {
    await authViewModel.refresh();
    if (authViewModel.loggedIn) {
      await profileTabViewModel.load(authViewModel.userId);
    }
  }

  aboutToDisappear(): void { profileTabViewModel.invalidate(); }

  private login(): void {
    this.navPathStack.pushPath(new NavPathInfo(RouterConstants.PAGE_LOGIN, ''));
  }

  private openAccounts(): void {
    this.navPathStack.pushPath(new NavPathInfo(RouterConstants.PAGE_ACCOUNTS, ''));
  }

  private confirmLogout(): void {
    const params: AlertDialogParamWithButtons = {
      title: $r('app.string.logout_title'),
      message: $r('app.string.logout_message'),
      autoCancel: true,
      primaryButton: {
        value: $r('app.string.action_cancel'),
        action: () => {}
      },
      secondaryButton: {
        value: $r('app.string.action_logout'),
        action: () => { this.logout(); }
      }
    };
    this.getUIContext().showAlertDialog(params);
  }

  private async logout(): Promise<void> {
    if (!await authViewModel.logout()) {
      notificationService.showError(this.getUIContext(), $r('app.string.logout_failed'));
      return;
    }
    this.category = PostCategory.ALL;
    profileTabViewModel.clear();
    postInteractionViewModel.clear();
    socialRichTextCache.clear();
    notificationService.showSuccess(this.getUIContext(), $r('app.string.logout_success'));
  }

  private updateBackToTopVisibility(): void {
    const shouldShow: boolean =
      scrollers.profile.currentOffset().yOffset >= CommonConstants.BACK_TO_TOP_SHOW_OFFSET_VP;
    if (this.showBackToTop !== shouldShow) {
      this.showBackToTop = shouldShow;
    }
  }

  private scrollToTop(): void {
    scrollers.profile.scrollToIndex(0, true, ScrollAlign.START);
  }

  private tryLoadMore(): void {
    if (!profileTabViewModel.loadMoreFailed) {
      profileTabViewModel.loadMore();
    }
  }

  private async refreshProfile(): Promise<void> {
    if (this.profileRefreshing) {
      return;
    }
    this.profileRefreshing = true;
    try {
      await authViewModel.refresh();
      if (authViewModel.loggedIn) {
        await profileTabViewModel.load(authViewModel.userId);
      }
    } finally {
      this.profileRefreshing = false;
    }
  }

  private fillShortContent(): void {
    const contentHeight: number = safeArea.contentTopInsetVp + this.statsHeightVp +
      this.mainHeightVp + this.footerHeightVp;
    if (this.viewportHeightVp > 0 && this.mainHeightVp > 0 && contentHeight <= this.viewportHeightVp) {
      this.tryLoadMore();
    }
  }

  @Builder
  private ShortcutEntry(icon: AppIconName, label: Resource, route: string) {
    Button({ type: ButtonType.Normal }) {
      Column({ space: $r('app.float.icon_text_gap') }) {
        AppIcon({ icon: icon, iconSize: $r('app.float.icon_navigation_size'), tint: ThemeColorController.brand() })
        Text(label).attributeModifier(new AppTextStyle(AppTextRole.BODY))
          .fontColor($r('app.color.hm_text_primary')).textAlign(TextAlign.Center)
          .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
      }.width('100%').accessibilityLevel('no-hide-descendants')
    }
    .layoutWeight(1).buttonStyle(ButtonStyleMode.TEXTUAL)
    .padding({ left: $r('app.float.space_4'), right: $r('app.float.space_4'),
      top: $r('app.float.space_8'), bottom: $r('app.float.space_8') })
    .borderRadius($r('app.float.radius_control'))
    .constraintSize({ minHeight: $r('app.float.control_min_height') })
    .accessibilityText(label)
    .onClick((): void => this.navPathStack.pushPath(new NavPathInfo(route, '')))
  }

  @Computed
  get visiblePosts(): WeiboPost[] {
    return this.category === PostCategory.ALL ? profileTabViewModel.posts :
      profileTabViewModel.posts.filter((post: WeiboPost): boolean => PostFilter.matches(post, this.category));
  }

  @Builder
  private listLeadingContent() {
    ListItem() { Row().height(safeArea.contentTopInsetVp) }
    if (authViewModel.loggedIn && profileTabViewModel.state === LoadState.READY &&
      profileTabViewModel.user.name.length > 0) {
      ListItem() { Row().height(appTypographyMetrics.profileStatsHeight(this.getUIContext())) }
        .onAreaChange((_oldArea: Area, newArea: Area) => this.statsHeightVp = Number(newArea.height))
      if (appTypographyMetrics.fontScale > 1 && profileTabViewModel.user.description.trim().length > 0) {
        ListItem() {
          Column() {
            SocialRichText({
              text: profileTabViewModel.user.description,
              entities: profileTabViewModel.user.descriptionEntities,
              fontSize: $r('app.float.type_secondary_size'),
              lineHeight: $r('app.float.type_secondary_line_height'),
              brandColor: ThemeColorController.brand(),
              navPathStack: this.navPathStack
            })
          }
          .width('100%')
          .padding($r('app.float.content_card_padding'))
          .backgroundColor($r('app.color.hm_card_background'))
          .borderRadius($r('app.float.radius_content_card'))
        }
        .margin({ bottom: $r('app.float.content_card_gap') })
      }
    }
    ListItem() { Row().height($r('app.float.space_16')) }
    if (!authViewModel.loggedIn) {
      ListItem() {
        Column({ space: $r('app.float.space_16') }) {
          AppIcon({
            icon: AppIconName.PERSON,
            iconSize: $r('app.float.icon_hero_size'),
            tint: ThemeColorController.brand()
          })
          Text(authViewModel.state === LoadState.ERROR
            ? $r('app.string.login_check_failed') : $r('app.string.profile_login_intro')).attributeModifier(new AppTextStyle(AppTextRole.BODY))
            .fontColor($r('app.color.hm_text_secondary')).textAlign(TextAlign.Center)
          if (authViewModel.state === LoadState.ERROR) {
            AppIconButton({ icon: AppIconName.REFRESH, label: $r('app.string.action_retry'),
              onTap: (): void => { authViewModel.refresh(); } })
          }
          Button($r('app.string.login_title')).backgroundColor(ThemeColorController.brand())
            .fontSize($r('app.float.type_body_size')).constraintSize({ minHeight: $r('app.float.control_min_height') })
            .onClick((): void => this.login())
          if (authViewModel.accounts.length > 0) {
            Button() {
            AppActionLabel({ icon: AppIconName.ACCOUNT_MANAGE, label: $r('app.string.action_manage_accounts') })
          }
          .accessibilityText($r('app.string.action_manage_accounts')).fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
              .type(ButtonType.Normal).borderRadius($r('app.float.radius_control'))
              .padding({ left: $r('app.float.space_16'), right: $r('app.float.space_16'),
                top: $r('app.float.space_8'), bottom: $r('app.float.space_8') }).buttonStyle(ButtonStyleMode.TEXTUAL)
              .onClick(() => this.openAccounts())
            .constraintSize({ minHeight: $r('app.float.control_min_height') })
          }
        }.width('100%').padding($r('app.float.space_20'))
      }
      .onAreaChange((_oldArea: Area, newArea: Area) => this.mainHeightVp = Number(newArea.height))
    } else {
      ListItem() {
        ProfileContent({
          viewModel: profileTabViewModel,
          navPathStack: this.navPathStack,
          showHeader: !(profileTabViewModel.state === LoadState.READY &&
            profileTabViewModel.user.name.length > 0)
        })
      }
      .onAreaChange((_oldArea: Area, newArea: Area) => this.mainHeightVp = Number(newArea.height))
      ListItem() {
        Flex({ direction: FlexDirection.Row, alignItems: ItemAlign.Stretch }) {
          this.ShortcutEntry(AppIconName.FAVORITE, $r('app.string.favorites_title'), RouterConstants.PAGE_FAVORITES)
          this.ShortcutEntry(AppIconName.DIRECT_MESSAGES, $r('app.string.direct_message_title'), RouterConstants.PAGE_DIRECT_MESSAGES)
          this.ShortcutEntry(AppIconName.ACCOUNT_MANAGE, $r('app.string.action_manage_accounts'), RouterConstants.PAGE_ACCOUNTS)
        }
        .width('100%')
        .attributeModifier(new AppCardStyle())
        .backgroundColor($r('app.color.hm_card_background'))
      }
      .margin({ bottom: $r('app.float.content_card_gap') })
    }
    if (authViewModel.loggedIn && profileTabViewModel.posts.length > 0) {
      ListItem() {
        PostCategoryBar({ selected: this.category, empty: this.visiblePosts.length === 0,
          more: profileTabViewModel.hasMore && !profileTabViewModel.loadingMore && !profileTabViewModel.loadMoreFailed,
          onSelect: (category: PostCategory): void => { this.category = category; },
          onMore: (): void => { profileTabViewModel.loadMore(); } })
      }.margin({ bottom: $r('app.float.space_12') })
    }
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
    if (authViewModel.loggedIn && profileTabViewModel.posts.length === 0) {
      ListItem() { Row().height(CommonConstants.shortContentScrollDistance(this.viewportHeightVp)) }
    }
    if (authViewModel.loggedIn && profileTabViewModel.loadingMore) {
      ListItem() {
        Row({ space: $r('app.float.space_8') }) {
          LoadingProgress().width($r('app.float.progress_size')).height($r('app.float.progress_size'))
          Text($r('app.string.loading_more')).attributeModifier(new AppTextStyle(AppTextRole.BODY)).fontColor($r('app.color.hm_text_secondary'))
        }.width('100%').justifyContent(FlexAlign.Center).padding($r('app.float.space_12'))
      }
    } else if (authViewModel.loggedIn && profileTabViewModel.loadMoreFailed) {
      ListItem() {
        Row() {
          LoadRecovery({ navPathStack: this.navPathStack, kind: profileTabViewModel.moreKind, fallback: $r('app.string.pagination_load_failed'),
            retry: (): void => { profileTabViewModel.loadMore(); } })
        }.width('100%').justifyContent(FlexAlign.Center)
      }
    }
    if (authViewModel.loggedIn) {
      ListItem() {
        Row() {
          AppIconButton({ icon: AppIconName.LOGOUT, label: $r('app.string.action_logout'), danger: true, controlId: 'profile_logout',
            onTap: (): void => { this.confirmLogout(); } })
        }.width('100%').justifyContent(FlexAlign.Center)
      }
      .onAreaChange((_oldArea: Area, newArea: Area) => this.footerHeightVp = Number(newArea.height))
    }
  }

  build() {
    ResponsiveContent() {
      Stack({ alignContent: gripSensor.bottomAlign }) {
        Refresh({ refreshing: this.profileRefreshing, promptText: $r('app.string.pull_to_refresh') }) {
          AppVirtualPagedList({
            itemKeys: authViewModel.loggedIn ? ListItemKeys.posts(this.visiblePosts) : [],
            scroller: scrollers.profile,
            cachedCount: CommonConstants.POST_LIST_CACHED_COUNT,
            reuseItems: false,
            prefetchDistance: CommonConstants.AUTO_LOAD_MORE_THRESHOLD,
            hasMore: authViewModel.loggedIn && profileTabViewModel.hasMore,
            loadingMore: profileTabViewModel.loadingMore,
            loadMoreBlocked: this.visiblePosts.length === 0 || profileTabViewModel.loadMoreFailed,
            springEdgeEffect: true,
            contentEndOffset: deviceService.wide ? 0 : safeArea.contentBottomInsetVp,
            leadingContent: this.listLeadingContent.bind(this),
            itemContent: this.postItem.bind(this),
            trailingContent: this.listTrailingContent.bind(this),
            onLoadMore: () => this.tryLoadMore(),
            onScrollingChanged: (_scrolling: boolean) => this.updateBackToTopVisibility(),
            onViewportHeightChanged: (heightVp: number) => {
              this.viewportHeightVp = heightVp;
              this.fillShortContent();
            }
          })
        }
        .width('100%')
        .height('100%')
        .onRefreshing(() => this.refreshProfile())

        if (this.showBackToTop) {
          GlassIconButton({
            icon: AppIconName.UP,
            label: $r('app.string.action_back_to_top'),
            controlId: 'profile_back_to_top',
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
