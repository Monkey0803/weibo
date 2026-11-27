import { ApiFailureKind, Result, WeiboPost } from '../model/WeiboModels';
import {
  ComposeMediaAttachment,
  ComposeMediaPolicy,
  ComposeMediaUploadState
} from '../model/ComposeMediaModels';
import { composeMediaService } from '../service/ComposeMediaService';
import { weiboRepository } from '../service/WeiboRepository';

@ObservedV2
export class ComposeViewModel {
  @Trace text: string = '';
  @Trace sending: boolean = false;
  @Trace errorMessage: string = '';
  @Trace failureKind: ApiFailureKind = ApiFailureKind.NONE;
  @Trace attachments: ComposeMediaAttachment[] = [];

  canSend(): boolean {
    return ComposeMediaPolicy.canSend(this.text, this.attachments.length, this.sending);
  }

  canAddImages(): boolean {
    return !this.sending && this.attachments.length < ComposeMediaPolicy.MAX_IMAGE_COUNT;
  }

  remainingImageCount(): number {
    return ComposeMediaPolicy.MAX_IMAGE_COUNT - this.attachments.length;
  }

  addAttachments(attachments: ComposeMediaAttachment[]): void {
    if (this.sending || attachments.length === 0) {
      return;
    }
    const remaining: number = this.remainingImageCount();
    const accepted: ComposeMediaAttachment[] = attachments.slice(0, remaining);
    const rejected: ComposeMediaAttachment[] = attachments.slice(remaining);
    composeMediaService.removeAll(rejected);
    this.attachments = this.attachments.concat(accepted);
  }

  removeAttachment(id: string): void {
    if (this.sending) {
      return;
    }
    const retained: ComposeMediaAttachment[] = [];
    this.attachments.forEach((attachment: ComposeMediaAttachment) => {
      if (attachment.id === id) {
        composeMediaService.remove(attachment);
      } else {
        retained.push(attachment);
      }
    });
    this.attachments = retained;
  }

  hasUploadFailure(): boolean {
    return this.attachments.some((attachment: ComposeMediaAttachment): boolean =>
      attachment.uploadState === ComposeMediaUploadState.FAILED);
  }

  cleanup(): void {
    if (this.sending) {
      return;
    }
    composeMediaService.removeAll(this.attachments);
    this.attachments = [];
  }

  async send(): Promise<Result<WeiboPost>> {
    if (!this.canSend()) {
      return Result.fail<WeiboPost>('');
    }
    this.sending = true;
    this.errorMessage = '';
    this.failureKind = ApiFailureKind.NONE;
    const pictureIds: string[] = [];
    for (let index: number = 0; index < this.attachments.length; index += 1) {
      const attachment: ComposeMediaAttachment = this.attachments[index];
      if (attachment.pictureId.length === 0) {
        attachment.uploadState = ComposeMediaUploadState.UPLOADING;
        const upload: Result<string> = await weiboRepository.uploadPicture(
          attachment.path, attachment.fileName, attachment.contentType);
        if (!upload.success || !upload.data) {
          attachment.uploadState = ComposeMediaUploadState.FAILED;
          this.sending = false;
          this.errorMessage = upload.message;
          this.failureKind = upload.failureKind;
          return Result.fail<WeiboPost>(upload.message, upload.authRequired,
            upload.failureKind, upload.statusCode);
        }
        attachment.pictureId = upload.data;
        attachment.uploadState = ComposeMediaUploadState.UPLOADED;
      }
      pictureIds.push(attachment.pictureId);
    }
    const result: Result<WeiboPost> = await weiboRepository.publish(this.text.trim(), pictureIds);
    this.sending = false;
    if (result.success) {
      this.text = '';
      this.cleanup();
    } else {
      this.errorMessage = result.message;
      this.failureKind = result.failureKind;
    }
    return result;
  }
}
