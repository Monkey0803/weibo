import { LoadRecovery } from './LoadRecovery';
import { EmotionTextEditor } from '../common/components/EmotionTextEditor';
import { EmotionEditorLimits } from '../common/constants/EmotionEditorLimits';
import { AppActionLabel } from '../common/components/AppActionLabel';
import { AppIconButton } from '../common/components/AppIconButton';
import { AppIconName } from '../common/constants/AppIconName';
import { KeyboardAvoidMode } from '@kit.ArkUI';
import { SocialRichText } from '../common/components/SocialRichText';
import { RouterConstants } from '../common/constants/RouterConstants';
import { appVisibility, AppVisibility } from '../service/AppVisibility';
import { UserContentLimits } from '../common/constants/UserContentLimits';
import { WeiboWriteOperation, WriteVerificationSnapshot } from '../service/WriteOperationGuard';
import { ThemeColorController } from '../service/ThemeColorController';
import { ListItemKeys } from '../service/ListItemKeys';
import { presentUnknownWrite } from '../service/WriteVerificationPresenter';
import { AppTextStyle, AppTextRole } from '../common/styles/AppVisualStyles';
import { DirectMessage, DirectMessageRouteParam } from '../model/DirectMessageModels';
import { LoadState, Result } from '../model/WeiboModels';
import { DirectMessageThreadViewModel } from '../viewmodel/DirectMessageThreadViewModel';
import { AuthViewModel, authViewModel } from '../viewmodel/AuthViewModel';
import { directMessageListViewModel } from '../viewmodel/DirectMessageListViewModel';
import { FailurePresentation } from '../service/FailurePresentation';
import { safeArea } from '../service/SafeAreaController';
import { scrollers } from '../service/ScrollerRegistry';
import { ResponsiveContent } from './ResponsiveContent';
import { PostDateDisplay, PostDateFormatter, PostDateKind } from '../service/PostDateFormatter';

@ComponentV2
export struct DirectMessageThreadPageView {
  @Param navPathStack: NavPathStack = new NavPathStack();
  @Param routeParam: DirectMessageRouteParam = new DirectMessageRouteParam('', '');
  @Param viewModel: DirectMessageThreadViewModel = new DirectMessageThreadViewModel();
  @Local appState: AppVisibility = appVisibility;
  @Local authState: AuthViewModel = authViewModel;
  @Local accountStale: boolean = false;
  @Local updatesPaused: boolean = false;
  @Local newMessages: number = 0;
  private updateTimer: number | undefined = undefined;
  private updateReads: number = 0;
  private pageVisible: boolean = false;
  private nearBottom: boolean = true;
  private scrollTimer: number | undefined = undefined;
  private active: boolean = false;
  private generation: number = 0;
  private previousKeyboardMode: KeyboardAvoidMode | undefined = undefined;

  aboutToAppear(): void {
    this.previousKeyboardMode = this.getUIContext().getKeyboardAvoidMode();
    this.getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE);
    this.active = true;
    this.generation++;
    this.load(this.generation);
  }

  aboutToDisappear(): void {
    if (this.previousKeyboardMode !== undefined &&
      this.getUIContext().getKeyboardAvoidMode() === KeyboardAvoidMode.RESIZE) {
      this.getUIContext().setKeyboardAvoidMode(this.previousKeyboardMode);
    }
    this.previousKeyboardMode = undefined;
    this.active = false;
    this.generation++;
    this.stopUpdates();
    this.viewModel.invalidate();
    if (this.scrollTimer !== undefined) {
      clearTimeout(this.scrollTimer);
      this.scrollTimer = undefined;
    }
  }

  private async load(generation: number = this.generation): Promise<void> {
    await this.viewModel.load(this.routeParam.userId, authViewModel.userId);
    if (this.active && generation === this.generation) {
      this.scrollToMessage(false, generation, this.viewModel.firstUnread(this.routeParam.unreadCount));
      this.scheduleUpdate();
    }
  }

  @Monitor('appState.foreground')
  private foregroundChanged(): void {
    if (this.appState.foreground) { this.updateReads = 0; this.scheduleUpdate(); }
    else { this.stopUpdates(); }
  }
  @Monitor('authState.userId', 'authState.loggedIn')
  private accountChanged(): void { this.stopUpdates(); this.viewModel.clear(); this.newMessages = 0; this.updatesPaused = true; this.accountStale = true; }

  private stopUpdates(): void {
    this.generation++;
    if (this.updateTimer !== undefined) { clearTimeout(this.updateTimer); this.updateTimer = undefined; }
    this.viewModel.cancelLatest();
  }

  private scheduleUpdate(): void {
    if (!this.active || !this.pageVisible || !this.appState.foreground || this.updatesPaused ||
      this.updateTimer !== undefined) { return; }
    if (this.updateReads >= UserContentLimits.MESSAGE_REFRESH_MAX_READS) { this.updatesPaused = true; return; }
    this.updateTimer = setTimeout((): void => {
      this.updateTimer = undefined;
      this.refreshLatest(false);
    }, UserContentLimits.MESSAGE_REFRESH_MS);
  }

  private async refreshLatest(manual: boolean): Promise<void> {
    if (this.viewModel.refreshingLatest || this.viewModel.sending || !this.active || !this.pageVisible ||
      !this.appState.foreground || this.viewModel.state === LoadState.LOADING) { this.scheduleUpdate(); return; }
    if (this.updateTimer !== undefined) { clearTimeout(this.updateTimer); this.updateTimer = undefined; }
    const generation: number = this.generation;
    if (manual) { this.updateReads = 0; }
    this.updateReads++;
    const previous: number = this.viewModel.items.length;
    const follow: boolean = this.nearBottom;
    const success: boolean = await this.viewModel.refreshLatest();
    if (!this.active || generation !== this.generation || !this.pageVisible || !this.appState.foreground) { return; }
    this.updatesPaused = !success;
    if (success) {
      const added: number = Math.max(0, this.viewModel.items.length - previous);
      if (added > 0 && follow && this.nearBottom) { this.scrollToMessage(true); }
      else { this.newMessages += added; }
    }
    this.scheduleUpdate();
  }

  private scrollToMessage(smooth: boolean, generation: number = this.generation, unread: number = -1): void {
    if (this.scrollTimer !== undefined) {
      clearTimeout(this.scrollTimer);
    }
    this.scrollTimer = setTimeout((): void => {
      if (this.active && generation === this.generation && this.viewModel.items.length > 0) {
        const offset = this.viewModel.hasOlder || this.viewModel.loadingOlder ? 2 : 1;
        const target = unread >= 0 ? unread : this.viewModel.items.length - 1;
        scrollers.directMessageThread.scrollToIndex(offset + target, smooth, unread >= 0 ? ScrollAlign.START : ScrollAlign.END);
      }
      this.scrollTimer = undefined;
    }, 50);
  }

  private async send(): Promise<void> {
    const generation: number = this.generation;
    const result: Result<DirectMessage> = await this.viewModel.send();
    if (!this.active || generation !== this.generation) {
      return;
    }
    if (presentUnknownWrite(this.getUIContext(), result,
      (): boolean => this.active && generation === this.generation,
      (operation: WeiboWriteOperation, _snapshot: WriteVerificationSnapshot): void => {
        if (operation.kind === 'message' && operation.target === this.routeParam.userId &&
          operation.content === this.viewModel.draft.trim()) { this.viewModel.draft = ''; }
      })) {
      return;
    }
    if (result.success) {
      directMessageListViewModel.refresh();
      this.scrollToMessage(true, generation);
      return;
    }
    FailurePresentation.show(this.getUIContext(), result, (): void => {
      this.navPathStack.pushPath(new NavPathInfo(RouterConstants.PAGE_LOGIN, ''));
    });
  }

  private dateText(value: string): ResourceStr {
    const display: PostDateDisplay = PostDateFormatter.full(value);
    if (display.kind === PostDateKind.FULL) {
      return $r('app.string.direct_message_date_full', display.first, display.second, display.third,
        PostDateFormatter.twoDigits(display.fourth), PostDateFormatter.twoDigits(display.fifth));
    }
    return display.raw;
  }

  @Builder
  private messageBubble(item: DirectMessage | undefined) {
    if (item !== undefined) {
    ListItem() {
      Row() {
        if (item.outgoing) {
          Blank().layoutWeight(1)
        }
        Column({ space: $r('app.float.label_gap') }) {
          SocialRichText({ text: item.text, emotionsOnly: true, copyPlainText: true, fillWidth: false })
          if (item.createdAt.length > 0) {
            Text(this.dateText(item.createdAt)).attributeModifier(new AppTextStyle(AppTextRole.METADATA))
              .fontColor($r('app.color.hm_text_secondary'))
          }
        }
        .alignItems(item.outgoing ? HorizontalAlign.End : HorizontalAlign.Start)
        .padding($r('app.float.space_12'))
        .constraintSize({ maxWidth: '78%' })
        .backgroundColor(item.outgoing ? $r('app.color.hm_card_glass') : $r('app.color.hm_card_background'))
        .borderRadius($r('app.float.radius_list_card'))
        if (!item.outgoing) {
          Blank().layoutWeight(1)
        }
      }
      .width('100%').padding({ left: $r('app.float.page_gutter'), right: $r('app.float.page_gutter'),
        bottom: $r('app.float.space_8') })
    }
    }
  }

  @Builder
  private conversation() {
    List({ scroller: scrollers.directMessageThread }) {
      ListItem() { Row().height(0) }
      if (this.viewModel.loadingOlder) {
        ListItem() {
          Row() { LoadingProgress().width($r('app.float.progress_size')).height($r('app.float.progress_size')) }
            .width('100%').justifyContent(FlexAlign.Center).padding($r('app.float.space_12'))
        }
      } else if (this.viewModel.olderFailed) {
        ListItem() {
          LoadRecovery({ navPathStack: this.navPathStack, kind: this.viewModel.olderKind,
            fallback: $r('app.string.pagination_load_failed'), retry: (): void => { this.viewModel.loadOlder(); } })
        }
      } else if (this.viewModel.hasOlder) {
        ListItem() {
          Button($r('app.string.direct_message_load_older')).fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
            .type(ButtonType.Normal).borderRadius($r('app.float.radius_control'))
            .padding({ left: $r('app.float.space_16'), right: $r('app.float.space_16'),
              top: $r('app.float.space_8'), bottom: $r('app.float.space_8') }).buttonStyle(ButtonStyleMode.TEXTUAL)
            .width('100%').onClick(() => this.viewModel.loadOlder())
          .constraintSize({ minHeight: $r('app.float.control_min_height') })
        }
      }
      if (this.viewModel.state === LoadState.LOADING) {
        ListItem() {
          Row() { LoadingProgress().width($r('app.float.progress_size')).height($r('app.float.progress_size')) }
            .width('100%').justifyContent(FlexAlign.Center).padding($r('app.float.space_20'))
        }
      } else if (this.viewModel.state === LoadState.ERROR) {
        ListItem() {
          Column({ space: $r('app.float.space_12') }) {
            LoadRecovery({ navPathStack: this.navPathStack, kind: this.viewModel.failureKind, fallback: $r('app.string.direct_message_unavailable'), disabled: this.viewModel.sending,
              retry: (): void => { this.load(this.generation); } })
          }.width('100%').alignItems(HorizontalAlign.Center).padding($r('app.float.space_20'))
        }
      } else if (this.viewModel.state === LoadState.EMPTY) {
        ListItem() {
          Text($r('app.string.direct_message_thread_empty')).attributeModifier(new AppTextStyle(AppTextRole.BODY)).width('100%').textAlign(TextAlign.Center)
            .fontColor($r('app.color.hm_text_secondary')).padding($r('app.float.space_20'))
        }
      }
      Repeat<string>(ListItemKeys.messages(this.viewModel.items))
        .each((item: RepeatItem<string>) => {
          if (ListItemKeys.messageAtKey(this.viewModel.items, item.index, item.item) !== undefined) {
            this.messageBubble(ListItemKeys.messageAtKey(this.viewModel.items, item.index, item.item))
          }
        })
        .key((key: string): string => key)
        .virtualScroll({ reusable: false })
      ListItem() { Row().height($r('app.float.space_8')) }
    }
    .width('100%').layoutWeight(1).edgeEffect(EdgeEffect.Spring)
    .onScrollIndex((_start: number, end: number): void => {
      const older = this.viewModel.hasOlder || this.viewModel.loadingOlder;
      this.nearBottom = end >= this.viewModel.items.length + (older ? 1 : 0);
      if (this.nearBottom) { this.newMessages = 0; }
    })
  }

  private composerBottomInset(): number {
    try {
      const context = this.getUIContext().getHostContext();
      const gap: number = context === undefined ? 0 :
        this.getUIContext().px2vp(context.resourceManager.getNumber($r('app.float.space_8').id));
      return gap + (safeArea.keyboardVisible ? 0 : safeArea.bottomInsetVp);
    } catch (error) {
      console.warn('DirectMessageThreadPageView.composerBottomInset failed');
      return 0;
    }
  }

  @Builder
  private composer() {
    Row({ space: $r('app.float.space_8') }) {
      EmotionTextEditor({ text: this.viewModel.draft, placeholder: $r('app.string.direct_message_input_hint'),
        limit: EmotionEditorLimits.MESSAGE_LENGTH, editable: !this.viewModel.sending && !this.accountStale,
        visibleLines: 4, verticalInset: $r('app.float.space_8'),
        editorInsets: { top: $r('app.float.space_8'), bottom: $r('app.float.space_8'),
          left: $r('app.float.space_12'), right: $r('app.float.space_12') },
        onChange: (text: string): void => { this.viewModel.draft = text; } })
        .borderRadius($r('app.float.radius_control'))
        .layoutWeight(1)
        .backgroundColor($r('app.color.hm_card_background'))
      AppIconButton({ icon: AppIconName.SEND, label: $r('app.string.action_send'),
        disabled: !this.viewModel.canSend() || this.accountStale, loading: this.viewModel.sending,
        tint: this.viewModel.canSend() ? $r('sys.color.white') : $r('app.color.hm_text_secondary'),
        surfaceColor: this.viewModel.canSend() ? ThemeColorController.brand() : $r('app.color.hm_card_background'),
        controlId: 'dm_send', onTap: (): void => { this.send(); } })
        .flexShrink(0)
    }
    .width('100%').alignItems(VerticalAlign.Bottom).flexShrink(0)
    .padding({ left: $r('app.float.page_gutter'), right: $r('app.float.page_gutter'),
      top: $r('app.float.space_8'), bottom: this.composerBottomInset() })
    .backgroundColor($r('app.color.hm_card_glass'))
  }

  build() {
    ResponsiveContent() {
      Column() {
        Row({ space: $r('app.float.space_8') }) {
          if (this.viewModel.state !== LoadState.ERROR && this.viewModel.state !== LoadState.LOADING &&
            !FailurePresentation.loginKind(this.viewModel.latestFailureKind)) {
            AppIconButton({ icon: AppIconName.REFRESH_MESSAGES, label: $r('app.string.dm_refresh_latest'),
              disabled: this.viewModel.sending, loading: this.viewModel.refreshingLatest,
              controlId: 'dm_refresh_latest', onTap: (): void => { this.refreshLatest(true); } })
          }
          if (this.newMessages > 0) {
            Button() {
              AppActionLabel({ icon: AppIconName.NEW_MESSAGES, label: $r('app.string.dm_new_messages', this.newMessages),
                tint: Color.White, stretch: true })
            }
              .accessibilityText($r('app.string.dm_new_messages', this.newMessages))
              .layoutWeight(1)
              .id('dm_new_messages')
              .constraintSize({ minHeight: $r('app.float.control_min_height') })
              .onClick((): void => { this.newMessages = 0; this.scrollToMessage(true); })
          }
        }.width('100%').margin({ top: safeArea.contentTopInsetVp })
        if (this.updatesPaused && FailurePresentation.loginKind(this.viewModel.latestFailureKind)) {
          LoadRecovery({ navPathStack: this.navPathStack, kind: this.viewModel.latestFailureKind })
        } else if (this.updatesPaused) {
          Text($r('app.string.dm_updates_paused')).attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
            .fontColor($r('app.color.hm_text_secondary')).width('100%')
          if (this.viewModel.latestGap) {
            Button($r('app.string.dm_reload_gap')).fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
              .constraintSize({ minHeight: $r('app.float.control_min_height') }).buttonStyle(ButtonStyleMode.TEXTUAL)
              .onClick((): void => { this.updatesPaused = false; this.updateReads = 0; this.load(); })
          }
          if (this.viewModel.latestError.length > 0) {
            Text(FailurePresentation.read(this.viewModel.latestFailureKind, $r('app.string.direct_message_unavailable'))).attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
              .fontColor($r('app.color.hm_error')).width('100%')
          }
        }
        if (this.accountStale) {
          Text($r('app.string.dm_account_changed')).attributeModifier(new AppTextStyle(AppTextRole.BODY))
            .fontColor($r('app.color.hm_text_secondary')).width('100%')
          AppIconButton({ icon: AppIconName.BACK, label: $r('app.string.action_back'), controlId: 'dm_account_back',
            onTap: (): void => { this.navPathStack.pop(); } })
        }
        this.conversation()
        this.composer()
      }.width('100%').height('100%')
      .onVisibleAreaChange([0], (visible: boolean): void => {
        this.pageVisible = visible;
        if (visible) { this.scheduleUpdate(); } else { this.stopUpdates(); }
      })
    }
  }
}
