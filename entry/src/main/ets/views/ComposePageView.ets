import { AppSheet } from '../common/components/AppSheet';
import { ComposeAssistKind } from '../model/ComposeAssistModels';
import { ComposeAssistViewModel } from '../viewmodel/ComposeAssistViewModel';
import { ComposeEmotionCache } from '../service/ComposeEmotionCache';
import { ComposeTextEdit, ComposeTextEditing } from '../service/ComposeTextEditing';
import { ComposeAssistPanel } from './ComposeAssistPanel';
import { ComposeAttachmentPreview } from './ComposeAttachmentPreview';
import { AppIconButton } from '../common/components/AppIconButton';
import { AppIconName } from '../common/constants/AppIconName';
import { UserContentLimits } from '../common/constants/UserContentLimits';
import { RouterConstants } from '../common/constants/RouterConstants';
import { appVisibility } from '../service/AppVisibility';
import { authViewModel } from '../viewmodel/AuthViewModel';
import { ComposeExitController } from '../model/ComposeDraft';
import { accountManager } from '../service/AccountManager';
import { WeiboSession } from '../service/WeiboSession';
import { WeiboWriteOperation, WriteVerificationSnapshot } from '../service/WriteOperationGuard';
import { KeyboardAvoidMode } from '@kit.ArkUI';
import { appTypographyMetrics } from '../common/styles/AppTypographyMetrics';
import { AdaptiveLayoutMetrics } from '../service/AdaptiveLayoutMetrics';
import { presentUnknownWrite } from '../service/WriteVerificationPresenter';
import { AppTextStyle, AppTextRole } from '../common/styles/AppVisualStyles';
import { common } from '@kit.AbilityKit';
import {
  ComposeMediaAttachment,
  ComposeMediaPickResult,
  ComposeMediaPolicy,
  ComposeMediaUploadState
} from '../model/ComposeMediaModels';
import { Result, WeiboPost } from '../model/WeiboModels';
import { ComposeViewModel } from '../viewmodel/ComposeViewModel';
import { composeMediaService } from '../service/ComposeMediaService';
import { FailurePresentation } from '../service/FailurePresentation';
import { notificationService } from '../service/NotificationService';
import { safeArea } from '../service/SafeAreaController';
import { feedViewModel } from '../viewmodel/FeedViewModel';
import { ResponsiveContent } from './ResponsiveContent';

@ComponentV2
struct ComposeMediaThumbnail {
  @Param previewUri: string = '';
  @Param uploadState: ComposeMediaUploadState = ComposeMediaUploadState.PENDING;
  @Param removalEnabled: boolean = true;
  @Param imageIndex: number = 0;
  @Event onPreview: () => void = (): void => {};
  @Event onRemove: () => void = (): void => {};

  build() {
    Stack({ alignContent: Alignment.TopEnd }) {
      Image(this.previewUri)
        .width('100%')
        .height('100%')
        .objectFit(ImageFit.Cover)
        .borderRadius($r('app.float.radius_media'))
        .onClick((): void => this.onPreview())
        .accessibilityText($r('app.string.compose_image_preview', this.imageIndex + 1))
        .focusable(true)
      if (this.uploadState === ComposeMediaUploadState.UPLOADING) {
        Column({ space: $r('app.float.space_4') }) {
          LoadingProgress()
            .width($r('app.float.icon_primary_size'))
            .height($r('app.float.icon_primary_size'))
          Text($r('app.string.media_uploading'))
            .attributeModifier(new AppTextStyle(AppTextRole.METADATA))
            .fontColor(Color.White)
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor($r('app.color.hm_scrim'))
        .borderRadius($r('app.float.radius_media'))
      } else if (this.uploadState === ComposeMediaUploadState.FAILED) {
        Text($r('app.string.media_upload_failed_short'))
          .width('100%')
          .padding($r('app.float.space_4'))
          .attributeModifier(new AppTextStyle(AppTextRole.METADATA))
          .fontColor(Color.White)
          .backgroundColor($r('app.color.hm_error'))
      }
      AppIconButton({ icon: AppIconName.REMOVE_IMAGE, label: $r('app.string.compose_image_remove', this.imageIndex + 1),
        tint: $r('sys.color.white'), surfaceColor: $r('app.color.hm_preview_control'),
        disabled: !this.removalEnabled, controlId: 'compose_remove_image',
        iconShadow: { radius: $r('app.float.compose_remove_shadow_radius'), color: $r('app.color.hm_scrim'),
          offsetX: 0, offsetY: $r('app.float.stroke_width') },
        onTap: (): void => this.onRemove() })
        .margin($r('app.float.space_4'))
    }
    .width('100%')
    .height($r('app.float.compose_attachment_height'))
  }
}

@ComponentV2
export struct ComposePageView {
  @Param navPathStack: NavPathStack = new NavPathStack();
  @Param exitController: ComposeExitController = new ComposeExitController();
  private appState = appVisibility;
  private authState = authViewModel;
  private editorAccount: string = '';
  private autosaveTimer: number | undefined = undefined;
  @Local accountStale: boolean = false;
  private leaving: boolean = false;
  @Param viewModel: ComposeViewModel = new ComposeViewModel();
  private active: boolean = false;
  @Local picking: boolean = false;
  private pickerGeneration: number = 0;
  @Local editorViewportHeight: number = 0;
  private editorController: TextAreaController = new TextAreaController();
  private emotionCache: ComposeEmotionCache = new ComposeEmotionCache();
  @Local assist: ComposeAssistViewModel = new ComposeAssistViewModel(this.emotionCache);
  @Local previewId: string = '';
  private selectionStart: number = 0;
  private selectionEnd: number = 0;
  private restoreCaret: number = -1;
  private previousKeyboardMode: KeyboardAvoidMode | undefined = undefined;

  aboutToAppear(): void {
    this.active = true;
    this.emotionCache.initialize(this.hostContext());
    this.editorAccount = accountManager.activeUserId;
    this.viewModel.restoreDraft(this.editorAccount);
    this.selectionStart = this.viewModel.text.length; this.selectionEnd = this.selectionStart;
    this.exitController.onBack = (): boolean => this.requestLeave();
    this.pickerGeneration++;
    this.previousKeyboardMode = this.getUIContext().getKeyboardAvoidMode();
    this.getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE);
  }

  @Monitor('appState.foreground')
  private appBackgroundChanged(): void {
    if (!this.appState.foreground && this.active && this.viewModel.hasDraft()) { this.viewModel.saveDraft(); }
  }
  @Monitor('authState.userId')
  private editorAccountChanged(): void {
    if (this.active && this.editorAccount !== this.authState.userId) {
      this.viewModel.saveDraft();
      this.accountStale = true;
      this.closeAssist();
    }
  }

  private scheduleSave(): void {
    if (this.autosaveTimer !== undefined) { clearTimeout(this.autosaveTimer); }
    this.autosaveTimer = setTimeout((): void => { this.autosaveTimer = undefined; this.viewModel.saveDraft(); }, UserContentLimits.DRAFT_AUTOSAVE_MS);
  }

  private requestLeave(): boolean {
    if (this.assist.kind !== ComposeAssistKind.NONE || this.previewId.length > 0) { this.closeAssist(); return true; }
    if (this.accountStale) { return false; }
    if (this.viewModel.draftCleanupPending) {
      if (this.viewModel.completePublishedDraft()) { return false; }
      notificationService.showError(this.getUIContext(), $r('app.string.draft_sent_cleanup_failed'));
      return true;
    }
    if (this.viewModel.sending) {
      notificationService.showInfo(this.getUIContext(), $r('app.string.draft_wait_sending'));
      return true;
    }
    if (!this.viewModel.hasDraft()) { return false; }
    const options: AlertDialogParamWithOptions = {
      title: $r('app.string.draft_leave_title'), message: $r('app.string.draft_leave_message'),
      buttons: [
        { value: $r('app.string.draft_keep_editing'), action: (): void => {} },
        { value: $r('app.string.draft_discard'), action: (): void => this.leaveEditor(false) },
        { value: $r('app.string.draft_save'), action: (): void => this.leaveEditor(true) }
      ]
    };
    this.getUIContext().showAlertDialog(options);
    return true;
  }

  private leaveEditor(save: boolean): void {
    if (!this.active || this.leaving) { return; }
    if (!(save ? this.viewModel.saveDraft() : this.viewModel.discardDraft())) {
      notificationService.showError(this.getUIContext(), $r('app.string.draft_save_failed'));
      return;
    }
    this.leaving = true;
    this.navPathStack.pop();
  }

  private hostContext(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  private async pickImages(): Promise<void> {
    if (!this.active || this.picking) { return; }
    const sequence: number = this.pickerGeneration;
    const session: number = WeiboSession.generation();
    this.picking = true;
    try {
      const result: ComposeMediaPickResult = await composeMediaService.pickImages(
        this.hostContext(), this.viewModel.remainingImageCount());
      if (!this.active || sequence !== this.pickerGeneration || session !== WeiboSession.generation()) {
        composeMediaService.removeAll(result.attachments);
        return;
      }
      this.viewModel.addAttachments(result.attachments);
      this.scheduleSave();
      if (result.failedCount > 0) {
        notificationService.showError(this.getUIContext(), $r('app.string.media_pick_failed'));
      }
    } finally {
      if (sequence === this.pickerGeneration) { this.picking = false; }
    }
  }

  private imageGridHeight(): number {
    const ui = this.getUIContext();
    const resources = this.hostContext().resourceManager;
    const tile: number = ui.px2vp(resources.getNumber($r('app.float.compose_attachment_height').id));
    const gap: number = ui.px2vp(resources.getNumber($r('app.float.media_grid_gap').id));
    return AdaptiveLayoutMetrics.attachmentGridHeight(this.viewModel.attachments.length, 3, tile, gap);
  }

  aboutToDisappear(): void {
    this.active = false;
    this.closeAssist();
    this.exitController.onBack = (): boolean => false;
    if (this.autosaveTimer !== undefined) { clearTimeout(this.autosaveTimer); this.autosaveTimer = undefined; }
    if (!this.leaving && this.viewModel.hasDraft()) { this.viewModel.saveDraft(); }
    this.pickerGeneration++;
    this.picking = false;
    if (this.previousKeyboardMode !== undefined &&
      this.getUIContext().getKeyboardAvoidMode() === KeyboardAvoidMode.RESIZE) {
      this.getUIContext().setKeyboardAvoidMode(this.previousKeyboardMode);
    }
    this.previousKeyboardMode = undefined;
    this.viewModel.cleanup();
  }

  private async send(): Promise<void> {
    const result: Result<WeiboPost> = await this.viewModel.send();
    if (!this.active) {
      return;
    }
    if (presentUnknownWrite(this.getUIContext(), result, (): boolean => this.active,
      (operation: WeiboWriteOperation, _snapshot: WriteVerificationSnapshot): void => this.viewModel.completeVerified(operation))) {
      return;
    }
    if (result.success) {
      if (this.viewModel.draftCleanupPending) {
        notificationService.showError(this.getUIContext(), $r('app.string.draft_sent_cleanup_failed'));
        return;
      }
      feedViewModel.refresh();
      notificationService.showSuccess(this.getUIContext(), $r('app.string.publish_success'));
      this.navPathStack.pop();
    } else {
      FailurePresentation.show(this.getUIContext(), result, (): void => {
        this.navPathStack.pushPath(new NavPathInfo(RouterConstants.PAGE_LOGIN, ''));
      });
    }
  }

  private editorHeight(): Length {
    const minimum: Length = appTypographyMetrics.inputMinHeight(this.getUIContext(), $r('app.float.space_16'), 3);
    const context = this.getUIContext().getHostContext();
    if (typeof minimum !== 'number' || context === undefined) { return minimum; }
    const gap: number = this.getUIContext().px2vp(context.resourceManager.getNumber($r('app.float.space_12').id));
    return AdaptiveLayoutMetrics.editorHeight(this.editorViewportHeight, this.imageGridHeight(), gap, minimum);
  }

  private openAssist(kind: ComposeAssistKind): void {
    if (!this.viewModel.canEdit() || this.accountStale) { return; }
    this.previewId = ''; this.assist.open(kind); this.editorController.stopEditing();
  }
  private closeAssist(): void { this.assist.close(); this.previewId = ''; }
  private insertAssist(text: string): void {
    if (!this.active || this.accountStale || this.editorAccount !== accountManager.activeUserId) { return; }
    const edit: ComposeTextEdit = this.viewModel.insertText(this.selectionStart, this.selectionEnd, text);
    if (!edit.accepted) { notificationService.showError(this.getUIContext(), $r('app.string.compose_limit_reached')); return; }
    this.selectionStart = edit.caret; this.selectionEnd = edit.caret; this.restoreCaret = edit.caret;
    this.scheduleSave(); this.closeAssist();
  }
  private sheetDismissed(): void {
    this.closeAssist();
    if (this.active && !this.accountStale && this.restoreCaret >= 0) {
      this.getUIContext().getFocusController().requestFocus('compose_editor');
      this.editorController.caretPosition(this.restoreCaret); this.restoreCaret = -1;
    }
  }
  private attachmentIndex(id: string): number {
    return this.viewModel.attachments.findIndex((item: ComposeMediaAttachment): boolean => item.id === id);
  }
  private previewIndex(): number { return this.attachmentIndex(this.previewId); }
  private previewUri(): string { return this.viewModel.attachments[this.previewIndex()]?.previewUri ?? ''; }
  private navigatePreview(direction: number): void {
    const item: ComposeMediaAttachment | undefined = this.viewModel.attachments[this.previewIndex() + direction];
    if (item !== undefined) { this.previewId = item.id; }
  }
  private movePreview(direction: number): void {
    if (this.viewModel.moveAttachment(this.previewId, direction)) { this.scheduleSave(); }
  }
  private removePreview(): void {
    const index: number = this.previewIndex();
    this.viewModel.removeAttachment(this.previewId); this.scheduleSave();
    this.previewId = this.viewModel.attachments[Math.min(index, this.viewModel.attachments.length - 1)]?.id ?? '';
  }
  @Builder
  private AssistSheet() {
    if (this.previewId.length > 0) {
      ComposeAttachmentPreview({ previewUri: this.previewUri(), imageIndex: this.previewIndex(), imageCount: this.viewModel.attachments.length,
        onNavigate: (direction: number): void => this.navigatePreview(direction),
        onMove: (direction: number): void => this.movePreview(direction), onRemove: (): void => this.removePreview() })
    } else {
      ComposeAssistPanel({ model: this.assist, onInsert: (text: string): void => this.insertAssist(text),
        onLogin: (): void => { this.closeAssist(); this.navPathStack.pushPath(new NavPathInfo(RouterConstants.PAGE_LOGIN, '')); } })
    }
  }

  build() {
    Stack() {
    Column() {
    ResponsiveContent() {
      if (this.accountStale) {
        Column({ space: $r('app.float.space_16') }) {
          Text($r('app.string.draft_account_changed')).attributeModifier(new AppTextStyle(AppTextRole.BODY))
            .fontColor($r('app.color.hm_text_secondary'))
          AppIconButton({ icon: AppIconName.BACK, label: $r('app.string.action_back'), controlId: 'compose_account_back',
            onTap: (): void => { this.navPathStack.pop(); } })
        }.width('100%').height('100%').justifyContent(FlexAlign.Center).padding($r('app.float.page_gutter'))
      } else {
      Column({ space: $r('app.float.space_12') }) {
        Scroll() {
          Column({ space: $r('app.float.space_12') }) {
            if (this.viewModel.draftCleanupPending) {
              Text($r('app.string.draft_sent_cleanup_failed')).attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
                .fontColor($r('app.color.hm_error')).width('100%')
            }
            if (this.viewModel.draftProblem) {
              Text($r('app.string.draft_save_failed')).attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
                .fontColor($r('app.color.hm_error')).width('100%')
            }
            TextArea({ controller: this.editorController, text: this.viewModel.text, placeholder: $r('app.string.compose_hint') })
              .id('compose_editor')
              .maxLength(ComposeTextEditing.MAX_LENGTH)
              .onTextSelectionChange((start: number, end: number): void => {
                if (this.assist.kind === ComposeAssistKind.NONE && this.previewId.length === 0) { this.selectionStart = start; this.selectionEnd = end; }
              })
              .fontSize($r('app.float.type_body_size'))
              .lineHeight($r('app.float.type_body_line_height'))
              .placeholderFont({ size: $r('app.float.type_secondary_size') })
              .height(this.editorHeight())
              .onChange((value: string): void => { this.viewModel.text = value; this.scheduleSave(); })
              .width('100%')
              .backgroundColor(Color.Transparent)
              .fontColor($r('app.color.hm_text_primary'))
              .placeholderColor($r('app.color.hm_text_secondary'))
              .borderRadius($r('app.float.radius_content_card'))
              .padding($r('app.float.space_16'))
              .enabled(this.viewModel.canEdit())
            if (this.viewModel.attachments.length > 0) {
              Grid() {
                ForEach(this.viewModel.attachments, (attachment: ComposeMediaAttachment) => {
                  GridItem() {
                    ComposeMediaThumbnail({
                      previewUri: attachment.previewUri, imageIndex: this.attachmentIndex(attachment.id),
                      onPreview: (): void => {
                        if (this.viewModel.canEdit()) { this.assist.close(); this.previewId = attachment.id; this.editorController.stopEditing(); }
                      },
                      uploadState: attachment.uploadState,
                      removalEnabled: this.viewModel.canEdit(),
                      onRemove: (): void => { this.viewModel.removeAttachment(attachment.id); this.scheduleSave(); }
                    })
                  }
                }, (attachment: ComposeMediaAttachment): string => attachment.id)
              }
              .columnsTemplate('1fr 1fr 1fr')
              .columnsGap($r('app.float.media_grid_gap'))
              .rowsGap($r('app.float.media_grid_gap'))
              .height(this.imageGridHeight())
              .width('100%')
              .scrollBar(BarState.Off)
            }
          }.width('100%')
        }
        .width('100%').layoutWeight(1).align(Alignment.Top)
        .padding({ left: $r('app.float.space_12'), right: $r('app.float.space_12') })
        .onSizeChange((_oldSize: SizeOptions, newSize: SizeOptions): void => {
          this.editorViewportHeight = Number(newSize.height);
        })
        Column() {
          Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.SpaceBetween, alignItems: ItemAlign.Center }) {
            Row() {
              AppIconButton({ icon: AppIconName.ATTACH_IMAGE, label: $r('app.string.action_add_images'),
                disabled: this.picking || !this.viewModel.canAddImages(), controlId: 'compose_add_images',
                onTap: (): void => { this.editorController.stopEditing(); this.pickImages(); } })
              AppIconButton({ icon: AppIconName.COMPOSE_MENTION, label: $r('app.string.compose_mention'),
                disabled: !this.viewModel.canEdit(), controlId: 'compose_mentions', onTap: (): void => this.openAssist(ComposeAssistKind.USERS) })
              AppIconButton({ icon: AppIconName.COMPOSE_TOPIC, label: $r('app.string.compose_topic'),
                disabled: !this.viewModel.canEdit(), controlId: 'compose_topics', onTap: (): void => this.openAssist(ComposeAssistKind.TOPICS) })
              AppIconButton({ icon: AppIconName.COMPOSE_EMOTION, label: $r('app.string.compose_emotion'),
                disabled: !this.viewModel.canEdit(), controlId: 'compose_emotions', onTap: (): void => this.openAssist(ComposeAssistKind.EMOTIONS) })
            }
            Text(this.viewModel.attachments.length.toString() + ' / ' + ComposeMediaPolicy.MAX_IMAGE_COUNT.toString())
              .attributeModifier(new AppTextStyle(AppTextRole.METADATA)).fontColor($r('app.color.hm_text_secondary'))
          }.width('100%')
          Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.SpaceBetween, alignItems: ItemAlign.Center }) {
            Text(this.viewModel.text.length.toString() + ' / ' + ComposeTextEditing.MAX_LENGTH.toString())
              .attributeModifier(new AppTextStyle(AppTextRole.METADATA)).fontColor($r('app.color.hm_text_secondary'))
            Button(this.viewModel.sending ? $r('app.string.media_publishing') : $r('app.string.action_publish'))
              .id('compose_publish').fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
              .type(ButtonType.Normal).borderRadius($r('app.float.radius_control'))
              .padding({ left: $r('app.float.space_16'), right: $r('app.float.space_16'),
                top: $r('app.float.space_8'), bottom: $r('app.float.space_8') })
              .constraintSize({ minHeight: $r('app.float.control_min_height') })
              .enabled(this.viewModel.canSend()).onClick((): void => { this.editorController.stopEditing(); this.send(); })
          }.width('100%')
        }.width('100%').padding($r('app.float.space_12'))
          .border({ width: { top: $r('app.float.stroke_width') }, color: $r('app.color.hm_divider') })
      }
      .width('100%')
      .height('100%')
      .padding({ top: $r('app.float.space_12') })
      .backgroundColor($r('app.color.hm_compose_surface')).borderRadius($r('app.float.radius_content_card'))
      .clip(true)


      }
    }
    }.width('100%').height('100%').padding({ left: $r('app.float.page_gutter'), right: $r('app.float.page_gutter'),
      top: safeArea.contentTopInsetVp, bottom: safeArea.contentBottomInsetVp })
    AppSheet({ visible: this.assist.kind !== ComposeAssistKind.NONE || this.previewId.length > 0,
      content: this.AssistSheet.bind(this), onClosing: (): void => this.closeAssist(), onDismiss: (): void => this.sheetDismissed() })
    }.width('100%').height('100%')
  }
}
