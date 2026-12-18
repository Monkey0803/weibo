import { DetailCommentComposer } from './DetailCommentComposer';
import { PostTimelineSorter } from '../service/PostTimelineSorter';
import { CommentOrderHeader } from './CommentOrderHeader';
import { readingStore } from '../service/ReadingStore';
import { AppIconButton } from '../common/components/AppIconButton';
import { AppIconName } from '../common/constants/AppIconName';
import { WeiboWriteOperation, WriteVerificationSnapshot } from '../service/WriteOperationGuard';
import { presentUnknownWrite } from '../service/WriteVerificationPresenter';
import { AppTextStyle, AppTextRole } from '../common/styles/AppVisualStyles';
import { CommentLoadMode, LoadState, PostRouteParam,
  WeiboComment,
  WeiboPost } from '../model/WeiboModels';
import { CommentSubmitOutcome, DetailViewModel } from '../viewmodel/DetailViewModel';
import { AuthViewModel, authViewModel } from '../viewmodel/AuthViewModel';
import { RouterConstants } from '../common/constants/RouterConstants';
import { CommonConstants } from '../common/constants/CommonConstants';
import { safeArea } from '../service/SafeAreaController';
import { scrollers } from '../service/ScrollerRegistry';
import { FailurePresentation } from '../service/FailurePresentation';
import { notificationService } from '../service/NotificationService';
import { MaterialController } from '../service/MaterialController';
import { ThemeColorController } from '../service/ThemeColorController';
import { appSettings } from '../model/AppSettings';
import { HdsBarWidthRangeOptions, HdsTabs, HdsTabsFloatingStyle } from '@kit.UIDesignKit';
import { ResponsiveContent } from './ResponsiveContent';
import { WeiboPostCard } from './WeiboPostCard';
import { AppVirtualPagedList } from '../common/components/AppVirtualPagedList';
import { ListItemKeys } from '../service/ListItemKeys';
import { AppSheet } from '../common/components/AppSheet';
import { CommentItemView } from './CommentItemView';
import { CommentRepliesView } from './CommentRepliesView';
import { CommentRepliesViewModel } from '../viewmodel/CommentRepliesViewModel';
import { AccountManager, accountManager } from '../service/AccountManager';



@ComponentV2
export struct DetailPageView {
  @Param navPathStack: NavPathStack = new NavPathStack();
  @Param routeParam: PostRouteParam = new PostRouteParam(new WeiboPost());
  @Local commentText: string = '';
  @Local tabsWidthVp: number = 0;
  @Local composerHeightVp: number = 64;
  @Local scrollToCommentsPending: boolean = false;
  @Local viewportHeightVp: number = 0;
  @Local postHeightVp: number = 0;
  @Local commentsHeaderHeightVp: number = 0;
  @Local commentsStateHeightVp: number = 0;
  private viewModel: DetailViewModel = new DetailViewModel(undefined, undefined, readingStore);
  @Local repliesVisible: boolean = false;
  private replies: CommentRepliesViewModel = new CommentRepliesViewModel();
  private accountState: AccountManager = accountManager;
  private authState: AuthViewModel = authViewModel;
  private afterRepliesDismiss: (() => void) | undefined = undefined;
  private active: boolean = false;
  private commentScrollTimer: number | undefined = undefined;

  @Monitor('accountState.activeUserId', 'authState.loggedIn')
  private accountChanged(): void {
    this.afterRepliesDismiss = undefined;
    this.repliesVisible = false;
    this.replies.close();
  }

  @Monitor('replies.state')
  private repliesStateChanged(): void {
    if (this.replies.state === LoadState.IDLE) { this.repliesVisible = false; }
  }

  private openReplies(comment: WeiboComment): void {
    this.getUIContext().getFocusController().clearFocus();
    this.replies.open(this.viewModel.post.mid.length > 0 ? this.viewModel.post.mid : this.viewModel.post.id, comment);
    this.repliesVisible = true;
  }

  private navigateFromReplies(action: () => void): void {
    this.afterRepliesDismiss = action;
    this.repliesVisible = false;
    this.replies.invalidate();
  }

  private repliesDismissed(): void {
    this.repliesVisible = false;
    this.replies.close();
    const action: (() => void) | undefined = this.afterRepliesDismiss;
    this.afterRepliesDismiss = undefined;
    if (this.active && action !== undefined) { action(); }
  }

  @Builder
  private repliesContent() {
    CommentRepliesView({
      model: this.replies,
      navPathStack: this.navPathStack,
      onNavigate: (action: () => void): void => this.navigateFromReplies(action)
    })
  }

  aboutToAppear(): void {
    this.active = true;
    readingStore.visit(this.routeParam.post);
    this.scrollToCommentsPending = this.routeParam.focusComments;
    this.viewModel.load(this.routeParam.post);
  }

  aboutToDisappear(): void {
    this.active = false;
    this.viewModel.invalidate();
    this.afterRepliesDismiss = undefined;
    this.repliesVisible = false;
    this.replies.close();
    if (this.commentScrollTimer !== undefined) { clearTimeout(this.commentScrollTimer); }
    this.commentScrollTimer = undefined;
  }

  private scrollToComments(): void {
    try {
      scrollers.detail.scrollToIndex(2, true, ScrollAlign.START);
    } catch (_err) {
      this.scrollToCommentsPending = true;
      return;
    }
  }

  private handleCommentListReady(width: number): void {
    if (width <= 0 || !this.scrollToCommentsPending) {
      return;
    }
    this.scrollToCommentsPending = false;
    this.commentScrollTimer = setTimeout((): void => {
      if (this.active) { this.scrollToComments(); }
      this.commentScrollTimer = undefined;
    }, 0);
  }

  private async sendComment(): Promise<void> {
    if (!this.canSendComment()) {
      return;
    }
    if (!authViewModel.loggedIn) {
      this.navPathStack.pushPath(new NavPathInfo(RouterConstants.PAGE_LOGIN, ''));
      return;
    }
    const outcome: CommentSubmitOutcome = await this.viewModel.createComment(this.commentText);
    if (!this.active) { return; }
    if (outcome === CommentSubmitOutcome.SENT) {
      this.commentText = '';
      notificationService.showSuccess(this.getUIContext(), $r('app.string.comment_sent'));
    } else if (outcome === CommentSubmitOutcome.SENT_REFRESH_FAILED) {
      this.commentText = '';
      notificationService.showWithAction(this.getUIContext(), $r('app.string.comment_sent_refresh_failed'),
        $r('app.string.action_retry'), () => this.viewModel.loadComments());
    } else if (outcome === CommentSubmitOutcome.RESULT_UNKNOWN) {
      if (!presentUnknownWrite(this.getUIContext(), this.viewModel.lastCommentResult, (): boolean => this.active,
        (operation: WeiboWriteOperation, _snapshot: WriteVerificationSnapshot): void => {
          if (operation.kind === 'comment' && operation.target === this.viewModel.post.id &&
            operation.content === this.commentText.trim()) { this.commentText = ''; }
        })) {
        notificationService.showError(this.getUIContext(), $r('app.string.comment_result_unknown'));
      }
    } else {
      FailurePresentation.show(this.getUIContext(), this.viewModel.lastCommentResult, (): void => {
        this.navPathStack.pushPath(new NavPathInfo(RouterConstants.PAGE_LOGIN, ''));
      });
    }
  }

  private canSendComment(): boolean {
    return this.commentText.trim().length > 0 && !this.viewModel.mutating;
  }

  private commentsRequireLogin(): boolean {
    const failure = this.viewModel.commentsFailure;
    return failure !== undefined && FailurePresentation.requiresLogin(failure);
  }

  private commentsErrorMessage(): ResourceStr {
    const failure = this.viewModel.commentsFailure;
    return failure === undefined ? $r('app.string.error_api_unavailable') : FailurePresentation.read(FailurePresentation.kind(failure), $r('app.string.error_api_unavailable'));
  }

  private moreCommentsRequireLogin(): boolean {
    const failure = this.viewModel.loadMoreCommentsFailure;
    return failure !== undefined && FailurePresentation.requiresLogin(failure);
  }

  private moreCommentsErrorMessage(): ResourceStr {
    const failure = this.viewModel.loadMoreCommentsFailure;
    if (this.moreCommentsRequireLogin() && !authViewModel.loggedIn) {
      return $r('app.string.error_login_required');
    }
    return failure === undefined ? $r('app.string.pagination_load_failed') : FailurePresentation.read(FailurePresentation.kind(failure), $r('app.string.pagination_load_failed'));
  }

  private retryMoreComments(): void {
    if (!this.moreCommentsRequireLogin()) { this.viewModel.loadMoreComments(); return; }
    const postId: string = this.viewModel.post.id;
    this.navPathStack.pushPath(new NavPathInfo(RouterConstants.PAGE_LOGIN, '', (info: PopInfo): void => {
      if (info.result !== undefined && this.active && this.viewModel.post.id === postId) {
        this.viewModel.loadComments();
      }
    }));
  }

  private retryComments(): void {
    if (this.commentsRequireLogin()) {
      const postId: string = this.viewModel.post.id;
      this.navPathStack.pushPath(new NavPathInfo(RouterConstants.PAGE_LOGIN, '', (_info: PopInfo): void => {
        if (this.active && this.viewModel.post.id === postId) { this.viewModel.loadComments(); }
      }));
    } else {
      this.viewModel.loadComments();
    }
  }

  private composerBarWidth(): number {
    return Math.max(this.tabsWidthVp - 2 * 16, 84);
  }

  private composerFloatingStyle(): HdsTabsFloatingStyle {
    const width: number = this.composerBarWidth();
    const barWidth: HdsBarWidthRangeOptions = {
      smallWidth: width,
      mediumWidth: width,
      largeWidth: width
    };
    const style: HdsTabsFloatingStyle = {
      barWidth: barWidth,
      barSideMargin: $r('app.float.space_16'),
      barBottomMargin: safeArea.bottomInsetVp,
      gradientMask: { maskColor: Color.Transparent },
      lightColor: ThemeColorController.brand(),
      systemMaterialEffect: MaterialController.params(appSettings.materialType,
        appSettings.materialLevel, appSettings.immersiveOn)
    };
    return style;
  }

  @Builder
  composerBackdrop() {
    Row()
      .width('100%')
      .height(this.composerHeightVp)
  }

  @Local latest: boolean = false;

  @Computed
  get orderedComments(): WeiboComment[] {
    return this.latest ? PostTimelineSorter.newestComments(this.viewModel.comments) : this.viewModel.comments;
  }

  @Builder
  commentsHeader() {
    CommentOrderHeader({ count: this.viewModel.commentsCount(), latest: this.latest,
      basic: this.viewModel.commentLoadMode === CommentLoadMode.BASIC && this.viewModel.commentsState !== LoadState.ERROR,
      onOrder: (latest: boolean): void => {
        if (latest === this.latest) { return; }
        this.latest = latest;
        this.scrollToComments();
      } })
  }

  @Builder
  commentsState() {
    if (this.viewModel.commentsState === LoadState.LOADING) {
      Column({ space: $r('app.float.space_8') }) {
        LoadingProgress().width($r('app.float.progress_size')).height($r('app.float.progress_size'))
        Text($r('app.string.loading')).attributeModifier(new AppTextStyle(AppTextRole.BODY)).fontColor($r('app.color.hm_text_secondary'))
      }
      .width('100%')
      .padding($r('app.float.space_20'))
    } else if (this.viewModel.commentsState === LoadState.EMPTY) {
      Text($r('app.string.empty_comments')).attributeModifier(new AppTextStyle(AppTextRole.BODY))
        .fontColor($r('app.color.hm_text_secondary'))
        .textAlign(TextAlign.Center)
        .width('100%')
        .padding($r('app.float.space_20'))
    } else if (this.viewModel.commentsState === LoadState.ERROR) {
      Column({ space: $r('app.float.space_8') }) {
        Text(this.commentsErrorMessage()).attributeModifier(new AppTextStyle(AppTextRole.BODY))
          .fontColor($r('app.color.hm_error'))
          .textAlign(TextAlign.Center)
        AppIconButton({ icon: this.commentsRequireLogin() ? AppIconName.LOGIN : AppIconName.REFRESH, label: this.commentsRequireLogin() ? $r('app.string.action_login') : $r('app.string.action_retry'),
          onTap: (): void => { this.retryComments(); } })
      }
      .width('100%')
      .padding($r('app.float.space_20'))
    }
  }

  @Builder
  private commentListLeadingContent() {
    ListItem() { Row().height(safeArea.contentTopInsetVp) }
      .margin({ bottom: $r('app.float.space_16') })
    ListItem() {
      WeiboPostCard({
        post: this.viewModel.post,
        navPathStack: this.navPathStack,
        expanded: true,
        showMetrics: true,
        onCommentRequested: (): void => this.scrollToComments()
      })
    }
    .margin({ bottom: $r('app.float.space_20') })
    .onAreaChange((_oldArea: Area, newArea: Area) => this.postHeightVp = Number(newArea.height))
    ListItem() { this.commentsHeader() }
      .onAreaChange((_oldArea: Area, newArea: Area) => this.commentsHeaderHeightVp = Number(newArea.height))
    ListItem() { this.commentsState() }
      .onAreaChange((_oldArea: Area, newArea: Area) => this.commentsStateHeightVp = Number(newArea.height))
  }

  @Builder
  private commentItem(item: RepeatItem<string>, _scrolling: boolean) {
    Column() {
      CommentItemView({
        comment: this.orderedComments[item.index],
        navPathStack: this.navPathStack,
        showPreview: true,
        onOpenReplies: (): void => this.openReplies(this.orderedComments[item.index])
      })
      Divider().color($r('app.color.hm_divider'))
        .margin({ left: $r('app.float.detail_comment_indent') })
    }
  }

  @Builder
  private commentListTrailingContent() {
    if (this.viewModel.loadingMoreComments) {
      ListItem() {
        Row({ space: $r('app.float.space_8') }) {
          LoadingProgress().width($r('app.float.progress_size')).height($r('app.float.progress_size'))
          Text($r('app.string.loading_more')).attributeModifier(new AppTextStyle(AppTextRole.BODY)).fontColor($r('app.color.hm_text_secondary'))
        }.width('100%').justifyContent(FlexAlign.Center).padding($r('app.float.space_12'))
      }
    } else if (this.viewModel.manualComments) {
      ListItem() {
        Button($r('app.string.reading_more')).onClick((): void => { this.viewModel.loadMoreComments(); })
      }
    } else if (this.viewModel.stalledComments) {
      ListItem() {
        Button($r('app.string.action_refresh')).onClick((): void => { this.viewModel.loadComments(); })
      }
    } else if (this.viewModel.loadMoreCommentsFailed) {
      ListItem() {
        Column({ space: $r('app.float.space_8') }) {
          Text(this.moreCommentsErrorMessage()).attributeModifier(new AppTextStyle(AppTextRole.BODY))
            .fontColor($r('app.color.hm_error')).textAlign(TextAlign.Center)
          AppIconButton({ icon: this.moreCommentsRequireLogin() ? AppIconName.LOGIN : AppIconName.REFRESH,
            label: this.moreCommentsRequireLogin() ? $r('app.string.action_login') : $r('app.string.action_retry'),
            controlId: 'comments_more_action', onTap: (): void => this.retryMoreComments() })
        }.width('100%').padding($r('app.float.space_12'))
      }
    }
  }

  @Builder
  commentList() {
    AppVirtualPagedList({
      itemKeys: ListItemKeys.comments(this.orderedComments),
      scroller: scrollers.detail,
      cachedCount: CommonConstants.LIGHT_LIST_CACHED_COUNT,
      prefetchDistance: CommonConstants.AUTO_LOAD_MORE_THRESHOLD,
      hasMore: this.viewModel.commentsHasMore,
      loadingMore: this.viewModel.loadingMoreComments,
      loadMoreBlocked: this.viewModel.loadMoreCommentsFailed || this.viewModel.manualComments,
      contentEndOffset: Math.max(this.composerHeightVp + safeArea.bottomInsetVp,
        this.viewModel.comments.length === 0 ? CommonConstants.shortContentEndOffset(this.viewportHeightVp,
          safeArea.contentTopInsetVp + this.postHeightVp +
          this.commentsHeaderHeightVp + this.commentsStateHeightVp) : 0),
      leadingContent: this.commentListLeadingContent.bind(this),
      itemContent: this.commentItem.bind(this),
      trailingContent: this.commentListTrailingContent.bind(this),
      onLoadMore: () => this.viewModel.loadMoreComments(),
      onViewportChanged: (widthVp: number, heightVp: number) => {
        this.viewportHeightVp = heightVp;
        this.handleCommentListReady(widthVp);
      }
    })
  }

  @Builder
  detailTabs() {
    Stack({ alignContent: Alignment.Bottom }) {
      HdsTabs() {
        TabContent() {
          this.commentList()
        }
        .tabBar(this.composerBackdrop())
      }
      .barPosition(BarPosition.End)
      .barOverlap(true)
      .barHeight(this.composerHeightVp)
      .scrollable(false)
      // HDS 只负责同位置的材质背板，输入控件作为可聚焦浮层放在其上方。
      .barBackgroundColor($r('app.color.hm_card_background'))
      .barFloatingStyle(this.composerFloatingStyle())
      .width('100%')
      .height('100%')
      .onAreaChange((_oldArea: Area, newArea: Area) => {
        const width: number = Number(newArea.width);
        if (width > 0 && width !== this.tabsWidthVp) {
          this.tabsWidthVp = width;
        }
      })

      Row() {
        DetailCommentComposer({
          commentText: this.commentText,
          sending: this.viewModel.mutating, sendEnabled: this.canSendComment(),
          onTextChange: (text: string): void => { this.commentText = text; },
          onSend: (): void => { this.sendComment(); },
          onMeasured: (height: number): void => {
            if (height !== this.composerHeightVp) { this.composerHeightVp = height; }
          }
        })
      }
      .width('100%')
      .padding({
        left: $r('app.float.space_16'),
        right: $r('app.float.space_16'),
        bottom: safeArea.bottomInsetVp
      })
    }
    .width('100%')
    .height('100%')
  }

  build() {
    Stack() {
      ResponsiveContent() {
        this.detailTabs()
      }
      AppSheet({
        visible: this.repliesVisible,
        initialSize: SheetSize.LARGE,
        onClosing: (): void => this.replies.invalidate(),
        onDismiss: (): void => this.repliesDismissed(),
        content: this.repliesContent.bind(this)
      })
    }.width('100%').height('100%')
  }
}
