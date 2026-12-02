import { WeiboWriteOperation } from '../service/WriteOperationGuard';
import { accountManager } from '../service/AccountManager';
import { WeiboSession } from '../service/WeiboSession';
import { ApiFailureKind, Result, WeiboPost } from '../model/WeiboModels';
import {
  ComposeMediaAttachment,
  ComposeMediaPolicy,
  ComposeMediaUploadState
} from '../model/ComposeMediaModels';
import { composeMediaService } from '../service/ComposeMediaService';
import { weiboRepository } from '../service/WeiboRepository';

export interface ComposePostRepository {
  uploadPicture(path: string, fileName: string, contentType: string): Promise<Result<string>>;
  publish(text: string, pictureIds: string[]): Promise<Result<WeiboPost>>;
}

@ObservedV2
export class ComposeViewModel {
  @Trace text: string = '';
  @Trace sending: boolean = false;
  @Trace errorMessage: string = '';
  @Trace failureKind: ApiFailureKind = ApiFailureKind.NONE;
  @Trace attachments: ComposeMediaAttachment[] = [];
  private readonly repository: ComposePostRepository;

  constructor(repository: ComposePostRepository = weiboRepository) { this.repository = repository; }

  private uploadAccountId: string = accountManager.activeUserId;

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

  completeVerified(operation: WeiboWriteOperation): void {
    const pictureIds: string[] = this.attachments.map((attachment: ComposeMediaAttachment): string => attachment.pictureId);
    const draft: WeiboWriteOperation = new WeiboWriteOperation(accountManager.activeUserId,
      'publish', '', JSON.stringify([this.text.trim(), pictureIds]));
    if (!this.sending && draft.key === operation.key) {
      this.text = '';
      this.cleanup();
    }
  }

  cleanup(): void {
    if (this.sending) {
      return;
    }
    composeMediaService.removeAll(this.attachments);
    this.attachments = [];
  }

  private resetUploadedPictures(): void {
    this.attachments.forEach((attachment: ComposeMediaAttachment): void => {
      attachment.pictureId = '';
      attachment.uploadState = ComposeMediaUploadState.PENDING;
    });
  }

  private accountChanged(): Result<WeiboPost> {
    this.sending = false;
    this.failureKind = ApiFailureKind.AUTH_EXPIRED;
    this.resetUploadedPictures();
    return Result.fail<WeiboPost>('', true, ApiFailureKind.AUTH_EXPIRED);
  }

  async send(): Promise<Result<WeiboPost>> {
    if (!this.canSend()) {
      return Result.fail<WeiboPost>('');
    }
    const accountId: string = accountManager.activeUserId;
    const generation: number = WeiboSession.generation();
    if (this.uploadAccountId !== accountId) {
      this.resetUploadedPictures();
      this.uploadAccountId = accountId;
    }
    this.sending = true;
    this.errorMessage = '';
    this.failureKind = ApiFailureKind.NONE;
    const pictureIds: string[] = [];
    for (let index: number = 0; index < this.attachments.length; index += 1) {
      const attachment: ComposeMediaAttachment = this.attachments[index];
      if (attachment.pictureId.length === 0) {
        attachment.uploadState = ComposeMediaUploadState.UPLOADING;
        const upload: Result<string> = await this.repository.uploadPicture(
          attachment.path, attachment.fileName, attachment.contentType);
        if (accountId !== accountManager.activeUserId || generation !== WeiboSession.generation()) {
          return this.accountChanged();
        }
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
    if (accountId !== accountManager.activeUserId || generation !== WeiboSession.generation()) {
      return this.accountChanged();
    }
    const result: Result<WeiboPost> = await this.repository.publish(this.text.trim(), pictureIds);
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
