import { AppIconName } from '../common/constants/AppIconName';
import { AppIcon } from '../common/components/AppIcon';
import { SlidersHorizontalIconSource } from '@yostar/keyline-icons/src/main/ets/icons/sliders-horizontal';
import { UserIconSource } from '@yostar/keyline-icons/src/main/ets/icons/user';
import { SearchIconSource } from '@yostar/keyline-icons/src/main/ets/icons/search';
import { HouseIconSource } from '@yostar/keyline-icons/src/main/ets/icons/house';
import { ComposeExitController } from '../model/ComposeDraft';
import { NoticePresentation, NoticeCallbacks } from '../service/shell/NoticePresentation';
import { SocialCountFormatter } from '../service/SocialCountFormatter';
import { appTypographyMetrics } from '../common/styles/AppTypographyMetrics';
import { AppUnreadBadge } from '../common/components/AppUnreadBadge';
import { AppTextStyle, AppTextRole } from '../common/styles/AppVisualStyles';
import { common } from '@kit.AbilityKit';
import { SegmentButtonV2Items, promptAction } from '@kit.ArkUI';
import {
  HdsTabs,
  HdsTabsController,
  HdsNavigation,
  HdsNavDestination,
  HdsNavigationTitleMode,
  HdsTabsFloatingStyle,
  HdsSideBar,
  HdsSideMenu,
  HdsSideMenuMainItem,
  HdsNavigationTitleBarOptions
} from '@kit.UIDesignKit';
import { appSettings } from '../model/AppSettings';
import { EntitySearchRouteParam, FeedKind, ImagePreviewRouteParam, LoadState, LoginRouteParam, PostRouteParam,
  RepostListRouteParam, SearchKind,
  SocialListKind, SocialListRouteParam, UserRouteParam,
  VideoRouteParam } from '../model/WeiboModels';
import { settingsViewModel } from '../viewmodel/SettingsViewModel';
import { authViewModel } from '../viewmodel/AuthViewModel';
import { antiPeep } from '../service/AntiPeep';
import { gripSensor } from '../service/GripSensor';
import { deviceService } from '../service/DeviceService';
import { scrollers } from '../service/ScrollerRegistry';
import { tabBarScrollController } from '../service/TabBarScrollController';
import { safeArea } from '../service/SafeAreaController';
import { CommonConstants } from '../common/constants/CommonConstants';
import { TabIndex } from '../common/constants/NavigationConstants';
import { RouterConstants } from '../common/constants/RouterConstants';
import { indexCustomTitleOptions, indexCustomTitleWithBottomOptions, indexDynamicHideParams, indexMaterialParams,
  indexTitleOptions, previewTitleOptions } from './IndexTitleStyle';
import { HomeTabView } from '../views/HomeTabView';
import { SearchTabView } from '../views/SearchTabView';
import { ProfileTabView } from '../views/ProfileTabView';
import { SettingsTabView } from '../views/SettingsTabView';
import { SettingsAppearanceView } from '../views/SettingsAppearanceView';
import { SettingsPrivacyView } from '../views/SettingsPrivacyView';
import { DetailPageView } from '../views/DetailPageView';
import { LoginPageView } from '../views/LoginPageView';
import { AccountsPageView } from '../views/AccountsPageView';
import { ProfilePageView } from '../views/ProfilePageView';
import { VideoPageView } from '../views/VideoPageView';
import { ImagePreviewTitle, ImagePreviewView } from '../views/ImagePreviewView';
import { MediaActionController } from '../service/MediaActionService';
import { PrivacyVeil } from '../views/PrivacyVeil';
import { AppSegmentButton } from '../common/components/AppSegmentButton';
import { AppSearch } from '../common/components/AppSearch';
import { feedViewModel } from '../viewmodel/FeedViewModel';
import { searchViewModel } from '../viewmodel/SearchViewModel';
import { profileTabViewModel } from '../viewmodel/ProfileViewModel';
import { ProfileMenuButton } from '../views/ProfileMenuButton';
import { notificationService, NoticeKind, NoticeRequest } from '../service/NotificationService';
import { MaterialController } from '../service/MaterialController';
import { ThemeColorController } from '../service/ThemeColorController';
import { backgroundImageService } from '../service/BackgroundImageService';
import { AppNoticeBar } from '../common/components/AppNoticeBar';
import { HotSearchPageView } from '../views/HotSearchPageView';
import { SocialListPageView } from '../views/SocialListPageView';
import { FavoritesPageView } from '../views/FavoritesPageView';
import { RepostListPageView } from '../views/RepostListPageView';
import { ComposePageView } from '../views/ComposePageView';
import { EntitySearchPageView } from '../views/EntitySearchPageView';
import { NotificationCenterPageView } from '../views/NotificationCenterPageView';
import { notificationCenterViewModel } from '../viewmodel/NotificationCenterViewModel';
import { DirectMessageRouteParam } from '../model/DirectMessageModels';
import { DirectMessageListPageView } from '../views/DirectMessageListPageView';
import { DirectMessageThreadPageView } from '../views/DirectMessageThreadPageView';
import { SocialRichText } from '../common/components/SocialRichText';
import { applyWeiboDialogSystemMaterial,
  WeiboButtonSystemMaterialModifier } from '../common/modifiers/SystemMaterialModifiers';

@Entry
@ComponentV2
struct Index {
  @Local currentTab: number = CommonConstants.DEFAULT_TAB_INDEX;
  @Local navPathStack: NavPathStack = new NavPathStack();
  @Local previewImageIndex: number = 0;
  @Local previewControlsVisible: boolean = true;
  @Local activeNotice: NoticeRequest = new NoticeRequest('', NoticeKind.INFO, 3000);
  private noticePresentation: NoticePresentation = this.createNoticePresentation();
  private previewMediaActions: MediaActionController = new MediaActionController();
  private composeExit: ComposeExitController = new ComposeExitController();
  private tabsController: HdsTabsController = new HdsTabsController();
  private feedSegments: SegmentButtonV2Items = new SegmentButtonV2Items([
    { text: $r('app.string.feed_following') },
    { text: $r('app.string.feed_hot') }
  ]);
  private searchSegments: SegmentButtonV2Items = new SegmentButtonV2Items([
    { text: $r('app.string.search_kind_all') },
    { text: $r('app.string.search_kind_realtime') },
    { text: $r('app.string.search_kind_hot') },
    { text: $r('app.string.search_kind_video') },
    { text: $r('app.string.search_kind_users') }
  ]);

  aboutToAppear(): void {
    const context: common.Context | undefined = this.getUIContext().getHostContext();
    settingsViewModel.init(context as common.Context);
    authViewModel.initialize(context as common.Context);
    notificationService.setPresenter((request: NoticeRequest): void => {
      this.presentNotice(request);
    }, (): void => { this.dismissNotice(); });
  }

  aboutToDisappear(): void {
    tabBarScrollController.detach();
    antiPeep.stop();
    gripSensor.stop();
    notificationService.setPresenter(undefined);
    this.dismissNotice();
  }

  private createNoticePresentation(): NoticePresentation {
    return new NoticePresentation(new NoticeCallbacks(
      (request: NoticeRequest, generation: number): Promise<number> => this.openNoticeDialog(request, generation),
      (dialogId: number): void => { this.getUIContext().getPromptAction().closeCustomDialog(dialogId); },
      (request: NoticeRequest): void => { notificationService.showPlain(this.getUIContext(), request); }
    ));
  }

  private dismissNotice(): void { this.noticePresentation.dismiss(); }

  private presentNotice(request: NoticeRequest): Promise<void> { return this.noticePresentation.present(request); }

  private openNoticeDialog(request: NoticeRequest, generation: number): Promise<number> {
    this.activeNotice = request;
    const options: promptAction.CustomDialogOptions = {
      builder: () => { this.noticeContent(generation); },
      isModal: false,
      autoCancel: false,
      alignment: DialogAlignment.Bottom,
      offset: { dx: 0, dy: -safeArea.contentBottomInsetVp },
      onDidDisappear: () => {
        this.noticePresentation.disappeared(generation);
      }
    };
    applyWeiboDialogSystemMaterial(options, true);
    return this.getUIContext().getPromptAction().openCustomDialog(options);
  }

  @Builder
  noticeContent(generation: number) {
    AppNoticeBar({
      message: this.activeNotice.message,
      kind: this.activeNotice.kind,
      actionText: this.activeNotice.actionText,
      onAction: () => { this.noticePresentation.performAction(generation); },
      onClose: () => {
        if (this.noticePresentation.accepts(generation)) {
          this.dismissNotice();
        }
      }
    })
  }

  private rootTitleOptions(): HdsNavigationTitleBarOptions {
    if (this.currentTab === TabIndex.SEARCH) {
      return indexCustomTitleWithBottomOptions(() => { this.searchTitle(); },
        () => { this.searchKindsTitle(); }, $r('app.float.search_title_segment_height'));
    }
    if (this.currentTab === TabIndex.PROFILE) {
      if (authViewModel.loggedIn && profileTabViewModel.state === LoadState.READY &&
        profileTabViewModel.user.name.length > 0) {
        return indexCustomTitleWithBottomOptions(() => { this.profileTitle(); },
          () => { this.profileStatsTitle(); }, appTypographyMetrics.profileStatsHeight(this.getUIContext()));
      }
      return indexCustomTitleOptions(() => { this.profileTitle(); });
    }
    if (this.currentTab === TabIndex.SETTINGS) {
      return indexCustomTitleOptions(() => { this.settingsTitle(); });
    }
    return indexCustomTitleOptions(() => { this.homeTitle(); });
  }

  private previewTitleOptions(param: ImagePreviewRouteParam): HdsNavigationTitleBarOptions {
    return previewTitleOptions(() => {
      this.previewTitleContent(param);
    });
  }

  @Builder
  previewTitleContent(param: ImagePreviewRouteParam) {
    ImagePreviewTitle({
      routeParam: param,
      currentIndex: this.previewImageIndex,
      mediaActions: this.previewMediaActions
    })
  }

  private titleBarAutoHide(): boolean {
    return appSettings.titleBarAutoHide && !(this.currentTab === TabIndex.SEARCH && searchViewModel.focused);
  }

  private searchSegmentIndex(): number {
    if (searchViewModel.kind === SearchKind.USERS) { return 4; }
    if (searchViewModel.kind === SearchKind.REALTIME) {
      return 1;
    }
    if (searchViewModel.kind === SearchKind.HOT) {
      return 2;
    }
    if (searchViewModel.kind === SearchKind.VIDEO) {
      return 3;
    }
    return 0;
  }

  private selectSearchSegment(index: number): void {
    if (index === 4) { searchViewModel.selectKind(SearchKind.USERS);
    } else if (index === 1) {
      searchViewModel.selectKind(SearchKind.REALTIME);
    } else if (index === 2) {
      searchViewModel.selectKind(SearchKind.HOT);
    } else if (index === 3) {
      searchViewModel.selectKind(SearchKind.VIDEO);
    } else {
      searchViewModel.selectKind(SearchKind.COMPREHENSIVE);
    }
  }

  private pageBackground(): ResourceColor {
    return appSettings.backgroundImagePath.length > 0 ? $r('app.color.hm_page_transparent') :
      $r('app.color.start_window_background');
  }

  private floatingStyle(): HdsTabsFloatingStyle {
    const style: HdsTabsFloatingStyle = {
      barBottomMargin: safeArea.bottomInsetVp,
      adaptToHandedness: appSettings.gripEnabled,
      systemMaterialEffect: indexMaterialParams(),
      gradientMask: { maskColor: Color.Transparent }
    };
    return style;
  }

  private boundScrollers(): Scroller[] {
    if (this.currentTab === TabIndex.SEARCH) {
      return [scrollers.search];
    }
    if (this.currentTab === TabIndex.PROFILE) {
      return [scrollers.profile];
    }
    if (this.currentTab === TabIndex.SETTINGS) {
      return [scrollers.settings];
    }
    return [scrollers.homeFor(feedViewModel.kind)];
  }

  private selectTab(index: number): void {
    if (this.currentTab === index) {
      return;
    }
    this.currentTab = index;
    tabBarScrollController.showOnTabChange();
  }

  private railItems(): HdsSideMenuMainItem[] {
    const items: HdsSideMenuMainItem[] = [];
    items.push(this.railItem('home', $r('app.string.tab_home'), HouseIconSource, TabIndex.HOME));
    items.push(this.railItem('search', $r('app.string.tab_search'), SearchIconSource, TabIndex.SEARCH));
    items.push(this.railItem('profile', $r('app.string.tab_profile'), UserIconSource, TabIndex.PROFILE));
    items.push(this.railItem('settings', $r('app.string.tab_settings'), SlidersHorizontalIconSource, TabIndex.SETTINGS));
    return items;
  }

  private railItem(id: string, label: ResourceStr, icon: ResourceStr, index: number): HdsSideMenuMainItem {
    return new HdsSideMenuMainItem({
      itemId: id,
      label: label,
      icon: icon,
      action: () => this.selectTab(index)
    });
  }

  @Builder
  settingsTitle() {
    Row() {
      Text($r('app.string.settings_title'))
        .attributeModifier(new AppTextStyle(AppTextRole.TITLE))
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.hm_text_primary'))
    }
    .width('100%')
    .padding({ left: $r('app.float.page_gutter'), right: $r('app.float.page_gutter') })
  }

  @Builder
  homeTitle() {
    Row({ space: $r('app.float.space_8') }) {
      Column() {
        AppSegmentButton({
          items: this.feedSegments,
          selectedIndex: feedViewModel.kind,
          config: {
            immersive: appSettings.immersiveOn,
            inMaterialScope: true
          },
          onSelectedIndexChange: (index: number) => {
            feedViewModel.select(index === 0 ? FeedKind.FOLLOWING : FeedKind.HOT);
          }
        })
      }
      .layoutWeight(1)
      .constraintSize({ minWidth: 0 })
      Button({ type: ButtonType.Circle }) {
        AppIcon({ icon: AppIconName.HOT, iconSize: $r('app.float.icon_disclosure_size'), tint: $r('sys.color.font_primary') })
      }
      .buttonStyle(ButtonStyleMode.TEXTUAL)
      .width($r('app.float.icon_button_size')).height($r('app.float.icon_button_size'))
      .flexShrink(0)
      .padding(0)
      .backgroundColor(appSettings.immersiveOn ? $r('app.color.hm_action_glass_fill') : Color.Transparent)
      .backdropBlur(appSettings.immersiveOn ? BlurStyle.COMPONENT_THICK : BlurStyle.NONE)
      .attributeModifier(new WeiboButtonSystemMaterialModifier(appSettings.immersiveOn, true))
      .accessibilityText($r('app.string.hot_search_title'))
      .onClick(() => this.navPathStack.pushPath(new NavPathInfo(RouterConstants.PAGE_HOT_SEARCH, '')))
      .constraintSize({ minHeight: $r('app.float.control_min_height') })
      Button({ type: ButtonType.Circle }) {
        AppIcon({ icon: AppIconName.COMPOSE, iconSize: $r('app.float.icon_disclosure_size'), tint: $r('sys.color.font_primary') })
      }
      .buttonStyle(ButtonStyleMode.TEXTUAL)
      .width($r('app.float.icon_button_size')).height($r('app.float.icon_button_size'))
      .flexShrink(0)
      .padding(0)
      .backgroundColor(appSettings.immersiveOn ? $r('app.color.hm_action_glass_fill') : Color.Transparent)
      .backdropBlur(appSettings.immersiveOn ? BlurStyle.COMPONENT_THICK : BlurStyle.NONE)
      .attributeModifier(new WeiboButtonSystemMaterialModifier(appSettings.immersiveOn, true))
      .accessibilityText($r('app.string.compose_title'))
      .onClick(() => {
        if (authViewModel.loggedIn) {
          this.navPathStack.pushPath(new NavPathInfo(RouterConstants.PAGE_COMPOSE, ''));
        } else {
          this.navPathStack.pushPath(new NavPathInfo(RouterConstants.PAGE_LOGIN, ''));
        }
      })
      .constraintSize({ minHeight: $r('app.float.control_min_height') })
      Button({ type: ButtonType.Circle }) {
        Stack({ alignContent: Alignment.TopEnd }) {
          AppIcon({ icon: AppIconName.BELL, iconSize: $r('app.float.icon_disclosure_size'), tint: $r('sys.color.font_primary') })
          if (notificationCenterViewModel.unreadAvailable && notificationCenterViewModel.counts.total() > 0) {
            AppUnreadBadge({ count: notificationCenterViewModel.counts.total(), compact: true,
              tint: $r('app.color.hm_error') })
              .offset({ x: $r('app.float.notification_badge_offset'), y: $r('app.float.notification_badge_offset_top') })
          }
        }
      }
      .buttonStyle(ButtonStyleMode.TEXTUAL)
      .width($r('app.float.icon_button_size')).height($r('app.float.icon_button_size'))
      .flexShrink(0)
      .padding(0)
      .backgroundColor(appSettings.immersiveOn ? $r('app.color.hm_action_glass_fill') : Color.Transparent)
      .backdropBlur(appSettings.immersiveOn ? BlurStyle.COMPONENT_THICK : BlurStyle.NONE)
      .attributeModifier(new WeiboButtonSystemMaterialModifier(appSettings.immersiveOn, true))
      .accessibilityText($r('app.string.notification_title'))
      .onClick(() => {
        if (authViewModel.loggedIn) {
          this.navPathStack.pushPath(new NavPathInfo(RouterConstants.PAGE_NOTIFICATIONS, ''));
        } else {
          this.navPathStack.pushPath(new NavPathInfo(RouterConstants.PAGE_LOGIN, ''));
        }
      })
      .constraintSize({ minHeight: $r('app.float.control_min_height') })
      Button({ type: ButtonType.Circle }) {
        AppIcon({
          icon: AppIconName.REFRESH,
          iconSize: $r('app.float.icon_disclosure_size'),
          tint: $r('sys.color.font_primary')
        })
      }
      .buttonStyle(ButtonStyleMode.TEXTUAL)
      .width($r('app.float.icon_button_size')).height($r('app.float.icon_button_size'))
      .flexShrink(0)
      .padding(0)
      .backgroundColor(appSettings.immersiveOn ? $r('app.color.hm_action_glass_fill') : Color.Transparent)
      .backdropBlur(appSettings.immersiveOn ? BlurStyle.COMPONENT_THICK : BlurStyle.NONE)
      .attributeModifier(new WeiboButtonSystemMaterialModifier(appSettings.immersiveOn, true))
      .accessibilityText($r('app.string.action_refresh'))
      .onClick(() => feedViewModel.refresh())
      .constraintSize({ minHeight: $r('app.float.control_min_height') })
    }
    .width('100%')
    .padding({ left: $r('app.float.space_16'), right: $r('app.float.space_8') })
  }

  @Builder
  searchTitle() {
    Row() {
      AppSearch({
        text: searchViewModel.query,
        placeholder: $r('app.string.search_hint'),
        useImmersiveMaterial: true,
        onChange: (value: string) => {
          searchViewModel.updateQuery(value);
        },
        onSubmit: (value: string) => {
          searchViewModel.search(value);
        },
        onSearchFocus: () => {
          searchViewModel.focused = true;
        },
        onSearchBlur: () => {
          searchViewModel.focused = false;
        }
      })
    }
    .width('100%')
    .padding({ left: $r('app.float.page_gutter'), right: $r('app.float.page_gutter') })
  }

  @Builder
  searchKindsTitle() {
    Row() {
      AppSegmentButton({
        items: this.searchSegments,
        selectedIndex: this.searchSegmentIndex(),
        config: { immersive: appSettings.immersiveOn, inMaterialScope: true },
        onSelectedIndexChange: (index: number) => this.selectSearchSegment(index)
      })
    }
    .width('100%')
    .height('100%')
    .padding({ left: $r('app.float.page_gutter'), right: $r('app.float.page_gutter') })
  }

  @Builder
  profileTitle() {
    Row({ space: $r('app.float.space_12') }) {
      if (authViewModel.loggedIn && profileTabViewModel.state === LoadState.READY &&
        profileTabViewModel.user.name.length > 0) {
        Image(profileTabViewModel.user.avatarUrl)
          .width($r('app.float.avatar_title_size'))
          .height($r('app.float.avatar_title_size'))
          .borderRadius('50%')
          .objectFit(ImageFit.Cover)
        Column({ space: $r('app.float.label_gap') }) {
          Text(profileTabViewModel.user.name)
            .attributeModifier(new AppTextStyle(AppTextRole.TITLE))
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.hm_text_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          if (appTypographyMetrics.fontScale <= 1 && profileTabViewModel.user.description.length > 0) {
            SocialRichText({
              text: profileTabViewModel.user.description,
              entities: profileTabViewModel.user.descriptionEntities,
              fontSize: $r('app.float.type_metadata_size'),
          lineHeight: $r('app.float.type_metadata_line_height'),
              fontColor: $r('app.color.hm_text_secondary'),
              maxLines: 1,
              brandColor: ThemeColorController.brand(),
              navPathStack: this.navPathStack
            })
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        ProfileMenuButton({ user: profileTabViewModel.user })
      } else {
        Text($r('app.string.profile_title'))
          .attributeModifier(new AppTextStyle(AppTextRole.TITLE))
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.hm_text_primary'))
      }
    }
    .width('100%')
    .padding({ left: $r('app.float.page_gutter'), right: $r('app.float.page_gutter') })
  }

  @Builder
  profileStat(count: number, label: ResourceStr, kind: number) {
    Column({ space: $r('app.float.label_gap') }) {
      Text(SocialCountFormatter.format(count, appSettings.languageMode))
        .attributeModifier(new AppTextStyle(AppTextRole.TITLE))
        .minFontSize($r('app.float.type_metadata_size'))
        .maxFontSize($r('app.float.type_title_size'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.hm_text_primary'))
      Text(label)
        .attributeModifier(new AppTextStyle(AppTextRole.METADATA))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .fontColor($r('app.color.hm_text_secondary'))
    }
    .layoutWeight(1)
    .accessibilityText(kind === SocialListKind.FOLLOWING ? $r('app.string.profile_following', count) :
      kind === SocialListKind.FOLLOWERS ? $r('app.string.profile_followers', count) :
        $r('app.string.profile_posts', count))
    .alignItems(HorizontalAlign.Center)
    .justifyContent(FlexAlign.Center)
    .onClick(() => {
      if (kind === SocialListKind.FOLLOWING || kind === SocialListKind.FOLLOWERS) {
        this.navPathStack.pushPath(new NavPathInfo(RouterConstants.PAGE_SOCIAL_LIST,
          new SocialListRouteParam(profileTabViewModel.user.id, kind, label)));
      }
    })
  }

  @Builder
  profileStatsTitle() {
    Row() {
      this.profileStat(profileTabViewModel.user.followingCount, $r('app.string.profile_following_label'),
        SocialListKind.FOLLOWING)
      this.profileStat(profileTabViewModel.user.followersCount, $r('app.string.profile_followers_label'),
        SocialListKind.FOLLOWERS)
      this.profileStat(profileTabViewModel.user.statusesCount, $r('app.string.profile_posts_label'), -1)
    }
    .width('100%')
    .height('100%')
    .padding({ left: $r('app.float.page_gutter'), right: $r('app.float.page_gutter') })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  homeContent() {
    HomeTabView({ navPathStack: this.navPathStack })
  }

  @Builder
  searchContent() {
    SearchTabView({ navPathStack: this.navPathStack })
  }

  @Builder
  profileContent() {
    ProfileTabView({ navPathStack: this.navPathStack })
  }

  @Builder
  settingsContent() {
    SettingsTabView({ navPathStack: this.navPathStack })
  }

  @Builder
  tabShell() {
    HdsTabs({ controller: this.tabsController, index: this.currentTab }) {
      TabContent() { this.homeContent() }
        .tabBar(this.barBuilder(AppIconName.HOME, $r('app.string.tab_home'), this.currentTab === TabIndex.HOME))
      TabContent() { this.searchContent() }
        .tabBar(this.barBuilder(AppIconName.SEARCH, $r('app.string.tab_search'), this.currentTab === TabIndex.SEARCH))
      TabContent() { this.profileContent() }
        .tabBar(this.barBuilder(AppIconName.PERSON, $r('app.string.tab_profile'),
          this.currentTab === TabIndex.PROFILE))
      TabContent() { this.settingsContent() }
        .tabBar(this.barBuilder(AppIconName.SETTINGS, $r('app.string.tab_settings'), this.currentTab === TabIndex.SETTINGS))
    }
    .barPosition(BarPosition.End)
    .scrollable(false)
    .animationDuration(0)
    .barOverlap(true)
    .barFloatingStyle(this.floatingStyle())
    .onChange((index: number) => {
      this.selectTab(index);
    })
    .onAppear(() => tabBarScrollController.attach(this.getUIContext(), this.tabsController, appSettings.tabBarAutoHide))
    .onDisAppear(() => tabBarScrollController.detach())
    .width('100%').height('100%')
    .backgroundColor($r('app.color.hm_page_transparent'))
  }

  @Builder
  sideRail() {
    HdsSideMenu({
      items: this.railItems(),
      selectedIndex: this.currentTab,
      $selectedIndex: (index: number) => this.selectTab(index)
    })
  }

  @Builder
  wideContent() {
    Column() {
      if (this.currentTab === TabIndex.SEARCH) {
        this.searchContent()
      } else if (this.currentTab === TabIndex.PROFILE) {
        this.profileContent()
      } else if (this.currentTab === TabIndex.SETTINGS) {
        this.settingsContent()
      } else {
        this.homeContent()
      }
    }.width('100%').height('100%')
  }

  @Builder
  wideShell() {
    HdsSideBar({
      isShowSideBar: true,
      sideBarContainerType: SideBarContainerType.Embed,
      sideBarPosition: SideBarPosition.Start,
      autoHide: false,
      minSideBarWidth: $r('app.float.rail_min_width'),
      maxSideBarWidth: $r('app.float.rail_max_width'),
      sideBarPanelBuilder: this.sideRail.bind(this),
      contentPanelBuilder: this.wideContent.bind(this)
    }).width('100%').height('100%')
  }

  @Builder
  barBuilder(icon: AppIconName, label: ResourceStr, active: boolean) {
    Column({ space: $r('app.float.label_gap') }) {
      AppIcon({
        icon: icon,
        iconSize: $r('app.float.icon_navigation_size'),
        tint: active ? ThemeColorController.brand() : $r('app.color.hm_text_secondary')
      })
      Text(label)
        .attributeModifier(new AppTextStyle(AppTextRole.COMPACT))
        .fontColor(active ? ThemeColorController.brand() : $r('app.color.hm_text_secondary'))
    }
    .width('100%').constraintSize({ minHeight: $r('app.float.tab_item_height') })
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  pageMap(name: string, pageInfos: Object) {
    if (name === RouterConstants.PAGE_DETAIL && pageInfos instanceof PostRouteParam) {
      HdsNavDestination() {
        Stack() {
          this.BackgroundLayer()
          DetailPageView({ navPathStack: this.navPathStack, routeParam: pageInfos })
        }
        .width('100%').height('100%')
        .backgroundColor($r('app.color.start_window_background'))
      }
      .titleBar(indexTitleOptions($r('app.string.detail_title')))
      .dynamicHideTitleBar(indexDynamicHideParams(appSettings.titleBarAutoHide))
      .bindToScrollable([scrollers.detail])
      .backgroundColor($r('app.color.start_window_background'))
    } else if (name === RouterConstants.PAGE_LOGIN) {
      HdsNavDestination() {
        Stack() {
          this.BackgroundLayer()
          LoginPageView({ navPathStack: this.navPathStack,
            guestMode: pageInfos instanceof LoginRouteParam && pageInfos.guestMode })
        }
        .width('100%').height('100%')
        .backgroundColor($r('app.color.start_window_background'))
      }
      .titleBar(indexTitleOptions(pageInfos instanceof LoginRouteParam && pageInfos.guestMode ?
        $r('app.string.guest_browsing_title') : $r('app.string.login_title')))
      .backgroundColor($r('app.color.start_window_background'))
    } else if (name === RouterConstants.PAGE_ACCOUNTS) {
      HdsNavDestination() {
        Stack() {
          this.BackgroundLayer()
          AccountsPageView({ navPathStack: this.navPathStack })
        }
        .width('100%').height('100%')
        .backgroundColor($r('app.color.start_window_background'))
      }
      .titleBar(indexTitleOptions($r('app.string.accounts_title')))
      .backgroundColor($r('app.color.start_window_background'))
    } else if (name === RouterConstants.PAGE_PROFILE && pageInfos instanceof UserRouteParam) {
      HdsNavDestination() {
        Stack() {
          this.BackgroundLayer()
          ProfilePageView({ navPathStack: this.navPathStack, routeParam: pageInfos })
        }
        .width('100%').height('100%')
        .backgroundColor($r('app.color.start_window_background'))
      }
      .titleBar(indexTitleOptions(pageInfos.title))
      .dynamicHideTitleBar(indexDynamicHideParams(appSettings.titleBarAutoHide))
      .bindToScrollable([scrollers.profilePage])
      .backgroundColor($r('app.color.start_window_background'))
    } else if (name === RouterConstants.PAGE_VIDEO && pageInfos instanceof VideoRouteParam) {
      HdsNavDestination() {
        Stack() {
          this.BackgroundLayer()
          VideoPageView({ routeParam: pageInfos })
        }
        .width('100%').height('100%')
        .backgroundColor($r('app.color.start_window_background'))
      }
      .titleBar(indexTitleOptions($r('app.string.video_title')))
      .backgroundColor($r('app.color.start_window_background'))
    } else if (name === RouterConstants.PAGE_IMAGE_PREVIEW && pageInfos instanceof ImagePreviewRouteParam) {
      HdsNavDestination() {
        ImagePreviewView({
          navPathStack: this.navPathStack,
          routeParam: pageInfos,
          controlsVisible: this.previewControlsVisible,
          mediaActions: this.previewMediaActions,
          onIndexChange: (index: number) => this.previewImageIndex = index,
          onControlsVisibleChange: (visible: boolean) => this.previewControlsVisible = visible
        })
      }
      .titleBar(this.previewTitleOptions(pageInfos))
      .hideBackButton(true)
      .hideTitleBar(!this.previewControlsVisible)
      .backgroundColor($r('app.color.hm_video_background'))
    } else if (name === RouterConstants.PAGE_HOT_SEARCH) {
      HdsNavDestination() {
        Stack() {
          this.BackgroundLayer()
          HotSearchPageView({ navPathStack: this.navPathStack })
        }
        .width('100%').height('100%')
        .backgroundColor($r('app.color.start_window_background'))
      }
      .titleBar(indexTitleOptions($r('app.string.hot_search_title')))
      .dynamicHideTitleBar(indexDynamicHideParams(appSettings.titleBarAutoHide))
      .bindToScrollable([scrollers.hotSearch])
      .backgroundColor($r('app.color.start_window_background'))
    } else if (name === RouterConstants.PAGE_SOCIAL_LIST && pageInfos instanceof SocialListRouteParam) {
      HdsNavDestination() {
        Stack() {
          this.BackgroundLayer()
          SocialListPageView({ navPathStack: this.navPathStack, routeParam: pageInfos })
        }
        .width('100%').height('100%')
        .backgroundColor($r('app.color.start_window_background'))
      }
      .titleBar(indexTitleOptions(pageInfos.title))
      .dynamicHideTitleBar(indexDynamicHideParams(appSettings.titleBarAutoHide))
      .bindToScrollable([scrollers.socialList])
      .backgroundColor($r('app.color.start_window_background'))
    } else if (name === RouterConstants.PAGE_REPOST_LIST && pageInfos instanceof RepostListRouteParam) {
      HdsNavDestination() {
        Stack() {
          this.BackgroundLayer()
          RepostListPageView({ navPathStack: this.navPathStack, routeParam: pageInfos })
        }
        .width('100%').height('100%')
        .backgroundColor($r('app.color.start_window_background'))
      }
      .titleBar(indexTitleOptions($r('app.string.reposts_title')))
      .dynamicHideTitleBar(indexDynamicHideParams(appSettings.titleBarAutoHide))
      .bindToScrollable([scrollers.repostList])
      .backgroundColor($r('app.color.start_window_background'))
    } else if (name === RouterConstants.PAGE_ENTITY_SEARCH && pageInfos instanceof EntitySearchRouteParam) {
      HdsNavDestination() {
        Stack() {
          this.BackgroundLayer()
          EntitySearchPageView({ navPathStack: this.navPathStack, routeParam: pageInfos })
        }
        .width('100%').height('100%')
        .backgroundColor($r('app.color.start_window_background'))
      }
      .titleBar(indexTitleOptions(pageInfos.title))
      .dynamicHideTitleBar(indexDynamicHideParams(appSettings.titleBarAutoHide))
      .bindToScrollable([scrollers.entitySearch])
      .backgroundColor($r('app.color.start_window_background'))
    } else if (name === RouterConstants.PAGE_FAVORITES) {
      HdsNavDestination() {
        Stack() { this.BackgroundLayer(); FavoritesPageView({ navPathStack: this.navPathStack }) }
          .width('100%').height('100%').backgroundColor($r('app.color.start_window_background'))
      }
      .titleBar(indexTitleOptions($r('app.string.favorites_title')))
      .bindToScrollable([scrollers.favorites])
      .backgroundColor($r('app.color.start_window_background'))
    } else if (name === RouterConstants.PAGE_COMPOSE) {
      HdsNavDestination() {
        Stack() {
          this.BackgroundLayer()
          ComposePageView({ navPathStack: this.navPathStack, exitController: this.composeExit })
        }
        .width('100%').height('100%')
        .backgroundColor($r('app.color.start_window_background'))
      }
        .titleBar(indexTitleOptions($r('app.string.compose_title')))
      .onBackPressed((): boolean => this.composeExit.onBack())
      .backgroundColor($r('app.color.start_window_background'))
    } else if (name === RouterConstants.PAGE_NOTIFICATIONS) {
      HdsNavDestination() {
        Stack() {
          this.BackgroundLayer()
          NotificationCenterPageView({ navPathStack: this.navPathStack })
        }
        .width('100%').height('100%')
        .backgroundColor($r('app.color.start_window_background'))
      }
      .titleBar(indexTitleOptions($r('app.string.notification_title')))
      .dynamicHideTitleBar(indexDynamicHideParams(appSettings.titleBarAutoHide))
      .bindToScrollable([scrollers.notifications])
      .backgroundColor($r('app.color.start_window_background'))
    } else if (name === RouterConstants.PAGE_DIRECT_MESSAGES) {
      HdsNavDestination() {
        Stack() {
          this.BackgroundLayer()
          DirectMessageListPageView({ navPathStack: this.navPathStack })
        }
        .width('100%').height('100%')
        .backgroundColor($r('app.color.start_window_background'))
      }
      .titleBar(indexTitleOptions($r('app.string.direct_message_title')))
      .dynamicHideTitleBar(indexDynamicHideParams(appSettings.titleBarAutoHide))
      .bindToScrollable([scrollers.directMessages])
      .backgroundColor($r('app.color.start_window_background'))
    } else if (name === RouterConstants.PAGE_DIRECT_MESSAGE_THREAD && pageInfos instanceof DirectMessageRouteParam) {
      HdsNavDestination() {
        Stack() {
          this.BackgroundLayer()
          DirectMessageThreadPageView({ routeParam: pageInfos, navPathStack: this.navPathStack })
        }
        .width('100%').height('100%')
        .backgroundColor($r('app.color.start_window_background'))
      }
      .titleBar(indexTitleOptions(pageInfos.title))
      .bindToScrollable([scrollers.directMessageThread])
      .backgroundColor($r('app.color.start_window_background'))
    } else if (name === RouterConstants.PAGE_SETTINGS_APPEARANCE) {
      HdsNavDestination() {
        Stack() {
          this.BackgroundLayer()
          SettingsAppearanceView()
        }
        .width('100%').height('100%')
        .backgroundColor($r('app.color.start_window_background'))
      }
      .titleBar(indexTitleOptions($r('app.string.settings_appearance_title')))
      .dynamicHideTitleBar(indexDynamicHideParams(appSettings.titleBarAutoHide))
      .bindToScrollable([scrollers.settingsAppearance])
      .backgroundColor($r('app.color.start_window_background'))
    } else if (name === RouterConstants.PAGE_SETTINGS_PRIVACY) {
      HdsNavDestination() {
        Stack() {
          this.BackgroundLayer()
          SettingsPrivacyView()
        }
        .width('100%').height('100%')
        .backgroundColor($r('app.color.start_window_background'))
      }
      .titleBar(indexTitleOptions($r('app.string.settings_privacy_title')))
      .dynamicHideTitleBar(indexDynamicHideParams(appSettings.titleBarAutoHide))
      .bindToScrollable([scrollers.settingsPrivacy])
      .backgroundColor($r('app.color.start_window_background'))
    }
  }

  @Builder
  BackgroundLayer() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor($r('app.color.start_window_background'))
      if (appSettings.backgroundImagePath.length > 0) {
        Image(backgroundImageService.toImageSource(appSettings.backgroundImagePath))
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Cover)
          .interpolation(ImageInterpolation.High)
          .autoResize(true)
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor($r('app.color.hm_background_scrim'))
      }
    }
    .width('100%')
    .height('100%')
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  build() {
    Stack() {
      this.BackgroundLayer()
      HdsNavigation(this.navPathStack) {
        if (deviceService.navigationWide) {
          this.wideShell()
        } else {
          this.tabShell()
        }
      }
      .titleBar(this.rootTitleOptions())
      .titleMode(HdsNavigationTitleMode.MINI)
      .hideBackButton(true)
      .dynamicHideTitleBar(indexDynamicHideParams(this.titleBarAutoHide(), this.currentTab !== TabIndex.SEARCH))
      .mode(NavigationMode.Stack)
      .navDestination(this.pageMap)
      .bindToScrollable(this.boundScrollers())
      .width('100%').height('100%')
      .backgroundColor(this.pageBackground())
      if (antiPeep.peeking) {
        PrivacyVeil()
      }
    }
    .width('100%').height('100%')
    .backgroundColor($r('app.color.start_window_background'))
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
