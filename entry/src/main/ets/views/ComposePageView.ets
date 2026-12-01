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
import { notificationService } from '../service/NotificationService';
import { safeArea } from '../service/SafeAreaController';
import { feedViewModel } from '../viewmodel/FeedViewModel';
import { ResponsiveContent } from './ResponsiveContent';

@ComponentV2
struct ComposeMediaThumbnail {
  @Param previewUri: string = '';
  @Param uploadState: ComposeMediaUploadState = ComposeMediaUploadState.PENDING;
  @Param removalEnabled: boolean = true;
  @Event onRemove: () => void = (): void => {};

  build() {
    Stack({ alignContent: Alignment.TopEnd }) {
      Image(this.previewUri)
        .width('100%')
        .height('100%')
        .objectFit(ImageFit.Cover)
        .borderRadius($r('app.float.radius_media'))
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
      Button() {
        Text('×')
          .attributeModifier(new AppTextStyle(AppTextRole.BODY))
          .fontWeight(FontWeight.Bold)
          .fontColor(Color.White)
          .textShadow({ radius: $r('app.float.compose_remove_shadow_radius'),
            color: $r('app.color.hm_scrim'), offsetX: 0, offsetY: $r('app.float.stroke_width') })
      }
        .width($r('app.float.compose_remove_hit_size'))
        .height($r('app.float.compose_remove_hit_size'))
        .margin($r('app.float.space_4'))
        .backgroundColor(Color.Transparent)
        .enabled(this.removalEnabled)
        .accessibilityText($r('app.string.action_remove_image'))
        .onClick(() => this.onRemove())
      .constraintSize({ minHeight: $r('app.float.control_min_height') })
    }
    .width('100%')
    .height($r('app.float.compose_attachment_height'))
  }
}

@ComponentV2
export struct ComposePageView {
  @Param navPathStack: NavPathStack = new NavPathStack();
  private viewModel: ComposeViewModel = new ComposeViewModel();

  private hostContext(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  private async pickImages(): Promise<void> {
    const result: ComposeMediaPickResult = await composeMediaService.pickImages(
      this.hostContext(), this.viewModel.remainingImageCount());
    this.viewModel.addAttachments(result.attachments);
    if (result.failedCount > 0) {
      notificationService.showError(this.getUIContext(), $r('app.string.media_pick_failed'));
    }
  }

  private imageGridHeight(): number {
    return Math.ceil(this.viewModel.attachments.length / 3) * 96 +
      Math.max(0, Math.ceil(this.viewModel.attachments.length / 3) - 1) * 4;
  }

  aboutToDisappear(): void {
    this.viewModel.cleanup();
  }

  private async send(): Promise<void> {
    const result: Result<WeiboPost> = await this.viewModel.send();
    if (result.success) {
      feedViewModel.refresh();
      notificationService.showSuccess(this.getUIContext(), $r('app.string.publish_success'));
      this.navPathStack.pop();
    } else {
      if (result.message.length > 0) {
        notificationService.showError(this.getUIContext(), result.message);
      } else if (this.viewModel.hasUploadFailure()) {
        notificationService.showError(this.getUIContext(), $r('app.string.media_upload_failed'));
      } else {
        notificationService.showError(this.getUIContext(), $r('app.string.mutation_failed'));
      }
    }
  }

  build() {
    ResponsiveContent() {
      Column({ space: $r('app.float.space_12') }) {
        Row().height(safeArea.contentTopInsetVp)
        TextArea({ text: this.viewModel.text, placeholder: $r('app.string.compose_hint') })
          .fontSize($r('app.float.type_body_size'))
          .lineHeight($r('app.float.type_body_line_height'))
          .placeholderFont({ size: $r('app.float.type_secondary_size') })
          .constraintSize({ minHeight: $r('app.float.input_min_height') })
          .onChange((value: string) => this.viewModel.text = value)
          .layoutWeight(1)
          .width('100%')
          .backgroundColor($r('app.color.hm_card_background'))
          .borderRadius($r('app.float.radius_content_card'))
          .padding($r('app.float.space_16'))
          .enabled(!this.viewModel.sending)
        if (this.viewModel.attachments.length > 0) {
          Grid() {
            ForEach(this.viewModel.attachments, (attachment: ComposeMediaAttachment) => {
              GridItem() {
                ComposeMediaThumbnail({
                  previewUri: attachment.previewUri,
                  uploadState: attachment.uploadState,
                  removalEnabled: !this.viewModel.sending,
                  onRemove: () => this.viewModel.removeAttachment(attachment.id)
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
        Row({ space: $r('app.float.space_8') }) {
          Button() {
            Row({ space: $r('app.float.space_4') }) {
              Image($r('app.media.icon_image'))
                .width($r('app.float.icon_primary_size'))
                .height($r('app.float.icon_primary_size'))
                .fillColor($r('app.color.hm_brand'))
              Text(this.viewModel.attachments.length.toString() + ' / ' +
                ComposeMediaPolicy.MAX_IMAGE_COUNT.toString())
                .attributeModifier(new AppTextStyle(AppTextRole.METADATA))
                .fontColor($r('app.color.hm_text_secondary'))
            }
          }
          .buttonStyle(ButtonStyleMode.TEXTUAL)
          .enabled(this.viewModel.canAddImages())
          .accessibilityText($r('app.string.action_add_images'))
          .onClick(() => this.pickImages())
          .constraintSize({ minHeight: $r('app.float.control_min_height') })
          Text(this.viewModel.text.length.toString() + ' / 2000')
            .attributeModifier(new AppTextStyle(AppTextRole.METADATA))
            .fontColor($r('app.color.hm_text_secondary'))
          Blank()
          if (this.viewModel.sending) {
            Button($r('app.string.media_publishing')).fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
              .type(ButtonType.Normal).borderRadius($r('app.float.radius_control'))
              .padding({ left: $r('app.float.space_16'), right: $r('app.float.space_16'),
                top: $r('app.float.space_8'), bottom: $r('app.float.space_8') })
              .enabled(false)
            .constraintSize({ minHeight: $r('app.float.control_min_height') })
          } else {
            Button($r('app.string.action_publish')).fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
              .type(ButtonType.Normal).borderRadius($r('app.float.radius_control'))
              .padding({ left: $r('app.float.space_16'), right: $r('app.float.space_16'),
                top: $r('app.float.space_8'), bottom: $r('app.float.space_8') })
              .enabled(this.viewModel.canSend())
              .onClick(() => this.send())
            .constraintSize({ minHeight: $r('app.float.control_min_height') })
          }
        }
        .width('100%')
      }
      .width('100%')
      .height('100%')
      .padding({ left: $r('app.float.page_gutter'), right: $r('app.float.page_gutter'),
        bottom: safeArea.contentBottomInsetVp })
    }
  }
}
