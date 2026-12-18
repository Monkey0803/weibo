import { ComposeTextEditing, ComposeTextEdit } from '../service/ComposeTextEditing';
import { ComposeDraft, ComposeDraftStorage } from '../model/ComposeDraft';
import { composeDraftStore } from '../service/ComposeDraftStore';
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
  @Trace uploadIndex: number = 0;
  @Trace sending: boolean = false;
  @Trace errorMessage: string = '';
  @Trace failureKind: ApiFailureKind = ApiFailureKind.NONE;
  @Trace attachments: ComposeMediaAttachment[] = [];
  private readonly repository: ComposePostRepository;

  private readonly drafts: ComposeDraftStorage;
  private draftAccountId: string = '';
  @Trace draftCleanupPending: boolean = false;
  @Trace draftProblem: boolean = false;
  @Trace draftNotice: Resource = $r('app.string.draft_save_failed');

  constructor(repository: ComposePostRepository = weiboRepository, drafts: ComposeDraftStorage = composeDraftStore) {
    this.repository = repository;
    this.drafts = drafts;
  }

  restoreDraft(accountId: string): void {
    this.draftAccountId = accountId;
    try {
      const draft: ComposeDraft = this.drafts.load(accountId);
      this.text = draft.text;
      this.attachments = draft.attachments;
      this.draftProblem = draft.missingAttachmentCount > 0;
      this.draftNotice = $r('app.string.draft_missing_images');
    } catch (_) {
      this.draftProblem = true;
      this.draftNotice = $r('app.string.draft_restore_failed');
    }
  }

  hasDraft(): boolean { return this.text.length > 0 || this.attachments.length > 0; }

  saveDraft(): boolean {
    if (this.draftCleanupPending || this.draftAccountId.length === 0) { return false; }
    const saved: boolean = this.drafts.save(this.draftAccountId, this.text, this.attachments);
    this.draftProblem = !saved;
    this.draftNotice = $r('app.string.draft_save_failed');
    return saved;
  }

  discardDraft(): boolean {
    if (!this.drafts.clear(this.draftAccountId)) {
      this.draftProblem = true;
      this.draftNotice = $r('app.string.draft_discard_failed');
      return false;
    }
    this.text = '';
    this.cleanup();
    return true;
  }

  private uploadAccountId: string = accountManager.activeUserId;

  canSend(): boolean {
    return !this.draftCleanupPending && ComposeMediaPolicy.canSend(this.text, this.attachments.length, this.sending);
  }

  canEdit(): boolean { return !this.sending && !this.draftCleanupPending; }

  canAddImages(): boolean {
    return this.canEdit() && this.attachments.length < ComposeMediaPolicy.MAX_IMAGE_COUNT;
  }

  remainingImageCount(): number {
    return ComposeMediaPolicy.MAX_IMAGE_COUNT - this.attachments.length;
  }

  addAttachments(attachments: ComposeMediaAttachment[]): void {
    if (!this.canEdit() || attachments.length === 0) {
      return;
    }
    const remaining: number = this.remainingImageCount();
    const accepted: ComposeMediaAttachment[] = attachments.slice(0, remaining);
    const rejected: ComposeMediaAttachment[] = attachments.slice(remaining);
    composeMediaService.removeAll(rejected);
    this.attachments = this.attachments.concat(accepted);
  }

  removeAttachment(id: string): void {
    if (!this.canEdit()) {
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

  appendShare(content: string): ComposeTextEdit {
    const end = this.text.length;
    return this.insertText(end, end, end > 0 ? '\n' + content : content);
  }

  insertText(start: number, end: number, insertion: string): ComposeTextEdit {
    if (!this.canEdit()) { return new ComposeTextEdit(this.text, start, false); }
    const edit: ComposeTextEdit = ComposeTextEditing.insert(this.text, start, end, insertion);
    if (edit.accepted) { this.text = edit.text; }
    return edit;
  }

  moveAttachment(id: string, direction: number): boolean {
    if (!this.canEdit() || Math.abs(direction) !== 1) { return false; }
    const index: number = this.attachments.findIndex((item: ComposeMediaAttachment): boolean => item.id === id);
    const target: number = index + direction;
    if (index < 0 || target < 0 || target >= this.attachments.length) { return false; }
    const reordered: ComposeMediaAttachment[] = this.attachments.slice();
    const item: ComposeMediaAttachment = reordered[index];
    reordered[index] = reordered[target]; reordered[target] = item;
    this.attachments = reordered;
    return true;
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
      this.completePublishedDraft();
    }
  }

  completePublishedDraft(): boolean {
    if (this.draftAccountId.length > 0 && !this.drafts.clear(this.draftAccountId)) {
      this.draftCleanupPending = true; return false;
    }
    this.draftCleanupPending = false;
    this.text = ''; this.cleanup(); return true;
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
    if (this.draftAccountId.length > 0 && this.draftAccountId !== accountId) { return this.accountChanged(); }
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
        this.uploadIndex = index + 1;
        let upload: Result<string>;
        try {
          upload = await this.repository.uploadPicture(attachment.path, attachment.fileName, attachment.contentType);
        } catch (_) {
          upload = Result.fail<string>('', false, ApiFailureKind.NETWORK);
        }
        this.uploadIndex = 0;
        if (accountId !== accountManager.activeUserId || generation !== WeiboSession.generation()) {
          return this.accountChanged();
        }
        if (!upload.success || !upload.data) {
          attachment.uploadState = ComposeMediaUploadState.FAILED;
          this.sending = false;
          this.errorMessage = upload.message;
          this.failureKind = upload.failureKind;
          return Result.fail<WeiboPost>(upload.message, upload.authRequired,
            upload.failureKind, upload.statusCode, upload.writeKey, upload.retryAfterMs);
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
    if (accountId !== accountManager.activeUserId || generation !== WeiboSession.generation()) { return this.accountChanged(); }
    this.sending = false;
    if (result.success) {
      this.completePublishedDraft();
    } else {
      this.errorMessage = result.message;
      this.failureKind = result.failureKind;
    }
    return result;
  }
}
