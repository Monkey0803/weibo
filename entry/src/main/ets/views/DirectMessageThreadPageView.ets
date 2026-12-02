import { WeiboWriteOperation, WriteVerificationSnapshot } from '../service/WriteOperationGuard';
import { appTypographyMetrics } from '../common/styles/AppTypographyMetrics';
import { ListItemKeys } from '../service/ListItemKeys';
import { presentUnknownWrite } from '../service/WriteVerificationPresenter';
import { AppTextStyle, AppTextRole } from '../common/styles/AppVisualStyles';
import { DirectMessage, DirectMessageRouteParam } from '../model/DirectMessageModels';
import { LoadState, Result } from '../model/WeiboModels';
import { DirectMessageThreadViewModel } from '../viewmodel/DirectMessageThreadViewModel';
import { authViewModel } from '../viewmodel/AuthViewModel';
import { directMessageListViewModel } from '../viewmodel/DirectMessageListViewModel';
import { notificationService } from '../service/NotificationService';
import { safeArea } from '../service/SafeAreaController';
import { scrollers } from '../service/ScrollerRegistry';
import { ResponsiveContent } from './ResponsiveContent';
import { PostDateDisplay, PostDateFormatter, PostDateKind } from '../service/PostDateFormatter';

@ComponentV2
export struct DirectMessageThreadPageView {
  @Param routeParam: DirectMessageRouteParam = new DirectMessageRouteParam('', '');
  private viewModel: DirectMessageThreadViewModel = new DirectMessageThreadViewModel();
  private scrollTimer: number | undefined = undefined;
  private active: boolean = false;
  private generation: number = 0;

  aboutToAppear(): void {
    this.active = true;
    this.generation++;
    this.load(this.generation);
  }

  aboutToDisappear(): void {
    this.active = false;
    this.generation++;
    this.viewModel.invalidate();
    if (this.scrollTimer !== undefined) {
      clearTimeout(this.scrollTimer);
      this.scrollTimer = undefined;
    }
  }

  private async load(generation: number = this.generation): Promise<void> {
    await this.viewModel.load(this.routeParam.userId, authViewModel.userId);
    if (this.active && generation === this.generation) {
      this.scrollToBottom(false, generation);
    }
  }

  private scrollToBottom(smooth: boolean, generation: number = this.generation): void {
    if (this.scrollTimer !== undefined) {
      clearTimeout(this.scrollTimer);
    }
    this.scrollTimer = setTimeout((): void => {
      if (this.active && generation === this.generation && this.viewModel.items.length > 0) {
        scrollers.directMessageThread.scrollToIndex(this.viewModel.items.length + 1, smooth, ScrollAlign.END);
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
      this.scrollToBottom(true, generation);
      return;
    }
    notificationService.showError(this.getUIContext(), result.message.length > 0 ? result.message :
      $r('app.string.direct_message_send_failed'));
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
          Text(item.text)
            .attributeModifier(new AppTextStyle(AppTextRole.BODY)).fontColor($r('app.color.hm_text_primary'))
            .copyOption(CopyOptions.LocalDevice)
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
      ListItem() { Row().height(safeArea.contentTopInsetVp) }
      if (this.viewModel.loadingOlder) {
        ListItem() {
          Row() { LoadingProgress().width($r('app.float.progress_size')).height($r('app.float.progress_size')) }
            .width('100%').justifyContent(FlexAlign.Center).padding($r('app.float.space_12'))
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
            Text(this.viewModel.errorMessage.length > 0 ? this.viewModel.errorMessage :
              $r('app.string.direct_message_unavailable')).attributeModifier(new AppTextStyle(AppTextRole.BODY)).fontColor($r('app.color.hm_error'))
            Button($r('app.string.action_retry')).fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
              .type(ButtonType.Normal).borderRadius($r('app.float.radius_control'))
              .padding({ left: $r('app.float.space_16'), right: $r('app.float.space_16'),
                top: $r('app.float.space_8'), bottom: $r('app.float.space_8') }).buttonStyle(ButtonStyleMode.TEXTUAL)
              .enabled(!this.viewModel.sending)
              .onClick(() => this.load(this.generation))
            .constraintSize({ minHeight: $r('app.float.control_min_height') })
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
  }

  @Builder
  private composer() {
    Row({ space: $r('app.float.space_8') }) {
      TextInput({ text: this.viewModel.draft, placeholder: $r('app.string.direct_message_input_hint') })
        .onChange((value: string): void => { this.viewModel.draft = value; })
        .fontSize($r('app.float.type_body_size'))
        .placeholderFont({ size: $r('app.float.type_secondary_size') })
        .padding({ top: $r('app.float.space_8'), bottom: $r('app.float.space_8'),
          left: $r('app.float.space_12'), right: $r('app.float.space_12') })
        .constraintSize({ minHeight: appTypographyMetrics.inputMinHeight(this.getUIContext(), $r('app.float.space_8')) })
        .borderRadius($r('app.float.radius_control'))
        .maxLength(1000).layoutWeight(1)
        .enabled(!this.viewModel.sending)
        .backgroundColor($r('app.color.hm_card_background'))
      Button() {
        if (this.viewModel.sending) {
          LoadingProgress().width($r('app.float.icon_primary_size')).height($r('app.float.icon_primary_size'))
        } else {
          SymbolGlyph($r('sys.symbol.paperplane_fill')).fontSize($r('app.float.icon_primary_size'))
            .fontColor([this.viewModel.canSend() ? Color.White : $r('app.color.hm_text_secondary')])
        }
      }
      .width($r('app.float.icon_button_size'))
      .height($r('app.float.icon_button_size'))
      .enabled(this.viewModel.canSend())
      .backgroundColor(this.viewModel.canSend() ? $r('app.color.hm_brand') : $r('app.color.hm_card_background'))
      .accessibilityText($r('app.string.action_send'))
      .onClick(() => this.send())
      .constraintSize({ minHeight: $r('app.float.control_min_height') })
    }
    .width('100%')
    .padding({ left: $r('app.float.page_gutter'), right: $r('app.float.page_gutter'),
      top: $r('app.float.space_8'), bottom: safeArea.contentBottomInsetVp })
    .backgroundColor($r('app.color.hm_card_glass'))
  }

  build() {
    ResponsiveContent() {
      Column() {
        this.conversation()
        this.composer()
      }.width('100%').height('100%')
    }
  }
}
