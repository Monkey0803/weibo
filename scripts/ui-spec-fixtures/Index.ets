import { searchHistory } from '../../../../main/ets/service/SearchHistoryStore';
import { OfflineReadingPage } from '../../../../main/ets/views/SavedReadingPosts';
// 仅编译进临时测试包：用真实页面/组件与本地假数据做尺寸验收，不发送业务写请求。
import { HomeTitleBar } from '../../../../main/ets/views/HomeTitleBar';
import { VideoPlaybackControls } from '../../../../main/ets/common/components/VideoPlaybackControls';
import { LoadState, FeedKind, WeiboPost, WeiboUser, WeiboMediaKind, WeiboLiveState,
  PostRouteParam, SocialListRouteParam, SocialListKind, EntitySearchRouteParam,
  RepostListRouteParam, UserRouteParam, ImagePreviewRouteParam, VideoRouteParam } from '../../../../main/ets/model/WeiboModels';
import { DirectMessageConversation, DirectMessageRouteParam } from '../../../../main/ets/model/DirectMessageModels';
import { WeiboNotification } from '../../../../main/ets/model/NotificationModels';
import { ReadingSection } from '../../../../main/ets/views/ReadingSection';
import { ReadingEntry, readingStore } from '../../../../main/ets/service/ReadingStore';
import { AppSearch } from '../../../../main/ets/common/components/AppSearch';
import { AppConfirmDialog } from '../../../../main/ets/common/components/AppConfirmDialog';
import { AppNoticeBar } from '../../../../main/ets/common/components/AppNoticeBar';
import { AppMenu } from '../../../../main/ets/common/components/AppMenu';
import { MenuSpec, MenuItemSpec } from '../../../../main/ets/common/components/MenuSpec';
import { SocialRichText } from '../../../../main/ets/common/components/SocialRichText';
import { ProfileViewModel } from '../../../../main/ets/viewmodel/ProfileViewModel';
import { profileTabViewModel } from '../../../../main/ets/viewmodel/ProfileViewModel';
import { directMessageListViewModel } from '../../../../main/ets/viewmodel/DirectMessageListViewModel';
import { feedViewModel } from '../../../../main/ets/viewmodel/FeedViewModel';
import { searchViewModel } from '../../../../main/ets/viewmodel/SearchViewModel';
import { notificationCenterViewModel } from '../../../../main/ets/viewmodel/NotificationCenterViewModel';
import { authViewModel } from '../../../../main/ets/viewmodel/AuthViewModel';
import { appSettings } from '../../../../main/ets/model/AppSettings';
import { deviceService } from '../../../../main/ets/service/DeviceService';
import { safeArea } from '../../../../main/ets/service/SafeAreaController';
import { ThemeColorController } from '../../../../main/ets/service/ThemeColorController';
import { scrollers } from '../../../../main/ets/service/ScrollerRegistry';
import { ResponsiveContent } from '../../../../main/ets/views/ResponsiveContent';
import { HomeTabView } from '../../../../main/ets/views/HomeTabView';
import { SearchTabView } from '../../../../main/ets/views/SearchTabView';
import { HotSearchPageView } from '../../../../main/ets/views/HotSearchPageView';
import { EntitySearchPageView } from '../../../../main/ets/views/EntitySearchPageView';
import { ProfileContent } from '../../../../main/ets/views/ProfileContent';
import { ProfilePageView } from '../../../../main/ets/views/ProfilePageView';
import { ProfileTabView } from '../../../../main/ets/views/ProfileTabView';
import { DetailPageView } from '../../../../main/ets/views/DetailPageView';
import { RepostListPageView } from '../../../../main/ets/views/RepostListPageView';
import { SocialListPageView } from '../../../../main/ets/views/SocialListPageView';
import { DirectMessageListPageView } from '../../../../main/ets/views/DirectMessageListPageView';
import { DirectMessageThreadPageView } from '../../../../main/ets/views/DirectMessageThreadPageView';
import { NotificationCenterPageView } from '../../../../main/ets/views/NotificationCenterPageView';
import { ComposePageView } from '../../../../main/ets/views/ComposePageView';
import { AccountsPageView } from '../../../../main/ets/views/AccountsPageView';
import { LoginPageView } from '../../../../main/ets/views/LoginPageView';
import { SettingsTabView } from '../../../../main/ets/views/SettingsTabView';
import { SettingsAppearanceView } from '../../../../main/ets/views/SettingsAppearanceView';
import { SettingsPrivacyView } from '../../../../main/ets/views/SettingsPrivacyView';
import { SettingsOptionRow } from '../../../../main/ets/views/SettingsOptionRow';
import { ImagePreviewView } from '../../../../main/ets/views/ImagePreviewView';
import { ImageTabView } from '../../../../main/ets/views/ImageTabView';
import { VideoPageView } from '../../../../main/ets/views/VideoPageView';
import { WeiboLiveCard } from '../../../../main/ets/views/WeiboLiveCard';
import { WeiboPostCard } from '../../../../main/ets/views/WeiboPostCard';
import { PrivacyVeil } from '../../../../main/ets/views/PrivacyVeil';
// UI_METRICS_IMPORT

function fixturePost(): WeiboPost {
  const post: WeiboPost = new WeiboPost();
  post.id = '0';
  post.user.id = '0';
  post.user.name = '微澜视觉规范 · 长姓名测试用户';
  post.user.avatarUrl = AppStorage.get<string>('ui-image') ?? '';
  post.text = '这是一段用于检查字体和行高的微博正文。正文自然换行，摘要清晰分级。\n第二段包含中文、English words、123456 和表情 🙂。\n#HarmonyOS# @微澜 https://example.com';
  post.createdAt = '2026-12-01T08:20:00+08:00';
  post.source = '微博网页版 · 很长的来源信息';
  post.likesCount = 12345;
  post.commentsCount = 99;
  post.repostsCount = 10;
  return post;
}

@Entry
@ComponentV2
struct Index {
  @Local screen: string = AppStorage.get<string>('ui-screen') ?? 'components';
  private profile: ProfileViewModel = new ProfileViewModel();
  private post: WeiboPost = fixturePost();
  private stack: NavPathStack = new NavPathStack();
  private fixtureWidth: Length = AppStorage.get<number>('ui-width') === 320 ? '320vp' : '100%';

  private driveTimer: number = -1;
  @Local progress: string = '';

  private prepareEndurance(): void {
    const posts: WeiboPost[] = [];
    for (let index = 1; index <= 120; index++) {
      const post = fixturePost();
      post.id = index.toString();
      post.user.name = 'QA ' + post.id;
      post.text = post.text.repeat(index % 3 + 1);
      if (index % 4 === 0) {
        const quote = fixturePost();
        quote.id = 'q' + post.id;
        post.repost = quote;
      }
      posts.push(post);
    }
    feedViewModel.hot.posts = posts;
    let index = 1;
    let direction = 1;
    let tick = 0;
    this.driveTimer = setInterval((): void => {
      const list = scrollers.homeFor(FeedKind.HOT);
      this.progress = (++tick).toString() + ':' + feedViewModel.hot.firstVisible;
      index += direction;
      if (index === posts.length || index === 1) { direction = -direction; }
      list.scrollToIndex(index, true, ScrollAlign.START);
    }, 2000);
  }

  aboutToDisappear(): void {
    if (this.driveTimer !== -1) { clearInterval(this.driveTimer); this.driveTimer = -1; }
  }

  aboutToAppear(): void {
    if (this.screen === 'reading' || this.screen === 'offline' || this.screen === 'feed-offline') {
      readingStore.data.enabled = true;
      readingStore.data.history = [new ReadingEntry(this.post)];
      const followed = fixturePost();
      followed.id = '202';
      followed.user.name = 'Offline Author';
      readingStore.data.following = [new ReadingEntry(followed)];
    }
    // UI_METRICS_SETUP
    safeArea.contentTopInsetVp = 0;
    safeArea.contentBottomInsetVp = 16;
    authViewModel.loggedIn = this.screen === 'groups' || this.screen === 'group-feed';
    if (this.screen === 'groups' || this.screen === 'group-feed') {
      readingStore.data.groups = [{ name: '设计 Design', authors: [this.post.user.id] },
        { name: 'Travel', authors: [] }];
    }
    this.post.user.avatarUrl = AppStorage.get<string>('ui-image') ?? '';
    this.profile.user = this.post.user;
    this.profile.user.description = '传播技术，分享生活。个人网站：https://example.com\n支持中文与 English 的完整简介。';
    this.profile.user.followingCount = 564;
    this.profile.user.followersCount = 1158000;
    this.profile.user.statusesCount = 61146;
    this.profile.user.verifiedReason = '开发者、内容创作者；认证信息很长时允许两行展示，避免与 IP 和操作按钮挤在一起。';
    this.profile.user.ipLocation = 'IP属地：美国';
    this.profile.user.location = '上海';
    this.profile.user.joinedAt = '2009-08-28';
    this.profile.state = LoadState.READY;
    this.profile.profileState = LoadState.READY;
    this.profile.postsState = LoadState.EMPTY;
    feedViewModel.kind = FeedKind.HOT;
    feedViewModel.hot.visited = true;
    feedViewModel.hot.state = LoadState.READY;
    feedViewModel.hot.posts = [this.post];
    feedViewModel.hot.hasMore = false;
    if (this.screen === 'resume') {
      const posts: WeiboPost[] = [];
      for (let index = 1; index <= 8; index++) {
        const post = fixturePost();
        post.id = index.toString();
        post.user.name = 'Reader ' + post.id;
        posts.push(post);
      }
      feedViewModel.hot.visited = false;
      feedViewModel.kind = FeedKind.FOLLOWING;
      feedViewModel.following.visited = true;
      feedViewModel.following.state = LoadState.READY;
      feedViewModel.following.posts = posts;
      feedViewModel.following.previousAnchor = '5';
      feedViewModel.following.previousHead = '3';
      feedViewModel.following.hasMore = false;
    }
    if (this.screen === 'feed-offline') {
      feedViewModel.hot.state = LoadState.ERROR;
      feedViewModel.hot.posts = [];
    }
    if (this.screen === 'group-feed') {
      feedViewModel.hot.visited = false;
      feedViewModel.kind = FeedKind.FOLLOWING;
      feedViewModel.following.visited = true;
      feedViewModel.following.state = LoadState.READY;
      feedViewModel.following.posts = [this.post];
      feedViewModel.following.hasMore = false;
    }
    if (this.screen === 'endurance') { this.prepareEndurance(); }
    searchViewModel.state = LoadState.READY;
    searchViewModel.posts = [this.post];
    searchViewModel.query = 'HarmonyOS';
    searchViewModel.keyword = 'HarmonyOS';
    searchViewModel.hasMore = false;
    if (this.screen === 'search-history') {
      searchHistory.items = ['HarmonyOS', 'Focus', '长搜索词示例与English'];
      searchViewModel.state = LoadState.IDLE;
      searchViewModel.query = '';
      searchViewModel.keyword = '';
      searchViewModel.posts = [];
    }
    if (this.screen === 'card') {
      this.post.user.name = 'River';
      this.post.source = 'Web';
      this.post.text = 'One\nTwo\nThree\nFour\nFive\nSix';
    }
    notificationCenterViewModel.state = LoadState.READY;
    const notification: WeiboNotification = new WeiboNotification();
    notification.id = 'fixture-notice';
    notification.actor = this.post.user;
    notification.text = '这是一条较长的评论通知，用于检查姓名、正文、时间和原微博摘要的布局。';
    notification.targetPostText = this.post.text;
    notification.createdAt = this.post.createdAt;
    notificationCenterViewModel.items = [notification];
    const counts: number[] = [1, 9, 10, 99, 1000, 0];
    const items: DirectMessageConversation[] = [];
    for (let index: number = 0; index < counts.length; index++) {
      const item: DirectMessageConversation = new DirectMessageConversation();
      item.user.id = 'fixture-' + index.toString();
      item.user.name = index === 2 ? '很长的会话名称需要正确省略而不挤压时间' : '会话 ' + counts[index].toString();
      item.user.avatarUrl = this.post.user.avatarUrl;
      item.lastMessage.text = index === 5 ? '' : '这是一段较长的私信摘要，用于验证文本省略、时间和角标对齐';
      item.lastMessage.createdAt = '2024-09-13T10:00:00+08:00';
      item.unreadCount = counts[index];
      items.push(item);
    }
    directMessageListViewModel.items = items;
    directMessageListViewModel.state = this.screen === 'empty' ? LoadState.EMPTY :
      this.screen === 'error' ? LoadState.ERROR : LoadState.READY;
    directMessageListViewModel.errorMessage = '网络暂时不可用，请稍后重试。Network unavailable, please try again.';
    directMessageListViewModel.hasMore = false;
    if (this.screen === 'media') {
      this.post.media.kind = WeiboMediaKind.IMAGE;
      this.post.media.imageUrls = [this.post.user.avatarUrl, this.post.user.avatarUrl, this.post.user.avatarUrl];
    }
  }

  @Builder
  private fixtureMenu() {
    AppMenu(MenuSpec.fromItems([
      new MenuItemSpec('copy', '复制链接 Copy link', (): void => {}),
      new MenuItemSpec('long', '较长的菜单操作名称用于检查放大后的两行排版', (): void => {})
    ]));
  }

  @Builder
  private componentGallery() {
    Scroll() {
      Column({ space: 16 }) {
        AppSearch({ placeholder: '搜索微博、用户或内容 Search…' })
        SettingsOptionRow({ title: '很长的设置名称用于验证换行 Long setting label' })
        AppConfirmDialog({ title: '确认操作 Confirmation',
          message: '这里是弹窗说明内容。放大字体后应自然换行，不与按钮重叠。Long confirmation message.',
          cancelLabel: '取消 Cancel', confirmLabel: '确认 Confirm' })
        AppNoticeBar({ message: '操作完成。此提示用于检查较长的反馈信息和关闭区域。' })
        Button('打开菜单').id('ui-open-menu').bindMenu(this.fixtureMenu())
      }.width('100%').padding(16)
    }.width('100%').height('100%')
  }

  @Builder
  private content() {
    if (this.screen === 'feed' || this.screen === 'resume' || this.screen === 'feed-offline' || this.screen === 'endurance' || this.screen === 'group-feed') {
      HomeTabView({ navPathStack: this.stack })
    } else if (this.screen === 'controls') {
      Column({ space: 16 }) {
        HomeTitleBar({ navPathStack: this.stack })
        Column() {
          VideoPlaybackControls({ controlsEnabled: true, playbackTimeSeconds: 15, videoDurationSeconds: 90 })
          VideoPlaybackControls({ fullscreenMode: true, playbackActive: true, controlsEnabled: true,
            playbackTimeSeconds: 3720, videoDurationSeconds: 7200 })
        }.backgroundColor(Color.Black)
      }.width('100%')
    } else if (this.screen === 'card') {
      Scroll() {
        WeiboPostCard({ post: this.post, navPathStack: this.stack })
      }
    } else if (this.screen === 'search' || this.screen === 'search-history') {
      SearchTabView({ navPathStack: this.stack })
    } else if (this.screen === 'hot') {
      HotSearchPageView({ navPathStack: this.stack })
    } else if (this.screen === 'entity') {
      EntitySearchPageView({ navPathStack: this.stack, routeParam: new EntitySearchRouteParam('HarmonyOS', '#HarmonyOS#') })
    } else if (this.screen === 'profile') {
      ResponsiveContent() {
        Scroll() { ProfileContent({ viewModel: this.profile, navPathStack: this.stack }) }.padding(16)
      }
    } else if (this.screen === 'profile-page') {
      ProfilePageView({ navPathStack: this.stack, routeParam: new UserRouteParam('0', '资料页') })
    } else if (this.screen === 'mine') {
      ProfileTabView({ navPathStack: this.stack })
    } else if (this.screen === 'detail') {
      DetailPageView({ navPathStack: this.stack, routeParam: new PostRouteParam(this.post) })
    } else if (this.screen === 'reposts') {
      RepostListPageView({ navPathStack: this.stack, routeParam: new RepostListRouteParam('0') })
    } else if (this.screen === 'social') {
      SocialListPageView({ navPathStack: this.stack, routeParam: new SocialListRouteParam('0', SocialListKind.FOLLOWING, '关注') })
    } else if (this.screen === 'dm' || this.screen === 'empty' || this.screen === 'error') {
      DirectMessageListPageView({ navPathStack: this.stack })
    } else if (this.screen === 'thread') {
      DirectMessageThreadPageView({ routeParam: new DirectMessageRouteParam('0', '会话') })
    } else if (this.screen === 'notifications') {
      NotificationCenterPageView({ navPathStack: this.stack })
    } else if (this.screen === 'compose') {
      ComposePageView({ navPathStack: this.stack })
    } else if (this.screen === 'accounts') {
      AccountsPageView({ navPathStack: this.stack })
    } else if (this.screen === 'login') {
      LoginPageView({ navPathStack: this.stack })
    } else if (this.screen === 'settings') {
      SettingsTabView({ navPathStack: this.stack })
    } else if (this.screen === 'appearance') {
      SettingsAppearanceView()
    } else if (this.screen === 'reading' || this.screen === 'groups') {
      Scroll() {
        ReadingSection({ navPathStack: this.stack })
      }
    } else if (this.screen === 'offline') {
      OfflineReadingPage({ navPathStack: this.stack })
    } else if (this.screen === 'privacy') {
      SettingsPrivacyView()
    } else if (this.screen === 'image') {
      ImagePreviewView({ routeParam: new ImagePreviewRouteParam([this.post.user.avatarUrl], 0) })
    } else if (this.screen === 'image-tab') {
      ImageTabView()
    } else if (this.screen === 'video') {
      VideoPageView({ routeParam: new VideoRouteParam('', this.post.user.avatarUrl) })
    } else if (this.screen === 'media') {
      Scroll() {
        Column({ space: 16 }) {
          WeiboPostCard({ post: this.post, navPathStack: this.stack })
          WeiboLiveCard({ posterUrl: this.post.user.avatarUrl, title: '直播封面与较长标题', state: WeiboLiveState.ENDED })
        }.padding(16)
      }
    } else if (this.screen === 'veil') {
      PrivacyVeil()
    } else {
      this.componentGallery()
    }
  }

  build() {
    Stack() {
      Column().width('100%').height('100%').backgroundColor($r('app.color.start_window_background'))
      if (appSettings.backgroundImagePath.length > 0) {
        Image('file://' + appSettings.backgroundImagePath).width('100%').height('100%').objectFit(ImageFit.Cover)
      }
      Column() {
        Text(this.screen === 'endurance' ? 'QA ' + this.progress : 'UI SPEC · ' + this.screen + ' ' + (AppStorage.get<string>('ui-config') ?? '')).fontSize(18).maxLines(1).height(44).id('ui-fixture-title')
          .fontColor($r('app.color.hm_text_primary'))
        Column() { this.content() }.width('100%').layoutWeight(1)
      }.width(this.fixtureWidth).height('100%')
    }.width('100%').height('100%')
  }
}
