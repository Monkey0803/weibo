import { AppActionLabel } from '../common/components/AppActionLabel';
import { AppIconName } from '../common/constants/AppIconName';
import { AppIcon } from '../common/components/AppIcon';
import { SocialRichText } from '../common/components/SocialRichText';
import { appTypographyMetrics } from '../common/styles/AppTypographyMetrics';
import { AppTextStyle, AppTextRole } from '../common/styles/AppVisualStyles';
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

@ComponentV2
export struct ProfileTabView {
  @Param navPathStack: NavPathStack = new NavPathStack();
  @Local showBackToTop: boolean = false;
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
    profileTabViewModel.clear();
    postInteractionViewModel.clear();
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
            Button($r('app.string.action_retry')).fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
              .type(ButtonType.Normal).borderRadius($r('app.float.radius_control'))
              .padding({ left: $r('app.float.space_16'), right: $r('app.float.space_16'),
                top: $r('app.float.space_8'), bottom: $r('app.float.space_8') }).buttonStyle(ButtonStyleMode.TEXTUAL)
              .onClick(() => authViewModel.refresh())
            .constraintSize({ minHeight: $r('app.float.control_min_height') })
          }
          Button($r('app.string.action_login')).fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
            .type(ButtonType.Normal).borderRadius($r('app.float.radius_control'))
            .padding({ left: $r('app.float.space_16'), right: $r('app.float.space_16'),
              top: $r('app.float.space_8'), bottom: $r('app.float.space_8') }).onClick(() => this.login())
          .constraintSize({ minHeight: $r('app.float.control_min_height') })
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
        Flex({ wrap: FlexWrap.Wrap }) {
          Button() {
            AppActionLabel({ icon: AppIconName.FAVORITE, label: $r('app.string.favorites_title') })
          }
          .accessibilityText($r('app.string.favorites_title')).fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
            .buttonStyle(ButtonStyleMode.TEXTUAL).constraintSize({ minHeight: $r('app.float.control_min_height') })
            .onClick(() => this.navPathStack.pushPath(new NavPathInfo(RouterConstants.PAGE_FAVORITES, '')))
          Button() {
            AppActionLabel({ icon: AppIconName.DIRECT_MESSAGES, label: $r('app.string.direct_message_title') })
          }
          .accessibilityText($r('app.string.direct_message_title')).fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
            .buttonStyle(ButtonStyleMode.TEXTUAL).constraintSize({ minHeight: $r('app.float.control_min_height') })
            .onClick(() => this.navPathStack.pushPath(new NavPathInfo(RouterConstants.PAGE_DIRECT_MESSAGES, '')))
        }.width('100%')
      }
      ListItem() {
        Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.SpaceBetween }) {
          Button() {
            AppActionLabel({ icon: AppIconName.ACCOUNT_MANAGE, label: $r('app.string.action_manage_accounts') })
          }
          .accessibilityText($r('app.string.action_manage_accounts')).fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
            .type(ButtonType.Normal).borderRadius($r('app.float.radius_control'))
            .padding({ left: $r('app.float.space_16'), right: $r('app.float.space_16'),
              top: $r('app.float.space_8'), bottom: $r('app.float.space_8') }).buttonStyle(ButtonStyleMode.TEXTUAL)
            .onClick(() => this.openAccounts())
          .constraintSize({ minHeight: $r('app.float.control_min_height'), maxWidth: '100%' })
          Button($r('app.string.action_logout')).fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
            .type(ButtonType.Normal).borderRadius($r('app.float.radius_control'))
            .padding({ left: $r('app.float.space_16'), right: $r('app.float.space_16'),
              top: $r('app.float.space_8'), bottom: $r('app.float.space_8') }).buttonStyle(ButtonStyleMode.TEXTUAL)
            .fontColor($r('app.color.hm_error')).onClick(() => this.confirmLogout())
          .constraintSize({ minHeight: $r('app.float.control_min_height'), maxWidth: '100%' })
        }
        .width('100%')
        .padding({ left: $r('app.float.page_gutter'), right: $r('app.float.page_gutter') })
      }
    }
  }

  @Builder
  private postItem(index: number, scrolling: boolean, key: string) {
    this.renderPost(ListItemKeys.postAtKey(profileTabViewModel.posts, index, key), scrolling)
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
        Button($r('app.string.action_retry')).fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
          .type(ButtonType.Normal).borderRadius($r('app.float.radius_control'))
          .padding({ left: $r('app.float.space_16'), right: $r('app.float.space_16'),
            top: $r('app.float.space_8'), bottom: $r('app.float.space_8') }).buttonStyle(ButtonStyleMode.TEXTUAL).width('100%')
          .onClick(() => profileTabViewModel.loadMore())
        .constraintSize({ minHeight: $r('app.float.control_min_height') })
      }
    }
    if (authViewModel.loggedIn) {
      ListItem() {
        Button($r('app.string.action_logout')).fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
          .type(ButtonType.Normal).borderRadius($r('app.float.radius_control'))
          .padding({ left: $r('app.float.space_16'), right: $r('app.float.space_16'),
            top: $r('app.float.space_8'), bottom: $r('app.float.space_8') }).buttonStyle(ButtonStyleMode.TEXTUAL)
          .fontColor($r('app.color.hm_error')).width('100%').onClick(() => this.confirmLogout())
        .constraintSize({ minHeight: $r('app.float.control_min_height') })
      }
      .onAreaChange((_oldArea: Area, newArea: Area) => this.footerHeightVp = Number(newArea.height))
    }
  }

  build() {
    ResponsiveContent() {
      Stack({ alignContent: gripSensor.bottomAlign }) {
        Refresh({ refreshing: this.profileRefreshing, promptText: $r('app.string.pull_to_refresh') }) {
          AppVirtualPagedList({
            itemKeys: authViewModel.loggedIn ? ListItemKeys.posts(profileTabViewModel.posts) : [],
            scroller: scrollers.profile,
            cachedCount: CommonConstants.POST_LIST_CACHED_COUNT,
            prefetchDistance: CommonConstants.AUTO_LOAD_MORE_THRESHOLD,
            hasMore: authViewModel.loggedIn && profileTabViewModel.hasMore,
            loadingMore: profileTabViewModel.loadingMore,
            loadMoreBlocked: profileTabViewModel.loadMoreFailed,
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
