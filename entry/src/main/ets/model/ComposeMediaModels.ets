export enum ComposeMediaUploadState {
  PENDING = 0,
  UPLOADING = 1,
  UPLOADED = 2,
  FAILED = 3
}

@ObservedV2
export class ComposeMediaAttachment {
  readonly id: string;
  readonly path: string;
  readonly previewUri: string;
  readonly fileName: string;
  readonly contentType: string;
  @Trace uploadState: ComposeMediaUploadState = ComposeMediaUploadState.PENDING;
  @Trace pictureId: string = '';

  constructor(id: string, path: string, previewUri: string, fileName: string, contentType: string) {
    this.id = id;
    this.path = path;
    this.previewUri = previewUri;
    this.fileName = fileName;
    this.contentType = contentType;
  }
}

export class ComposeMediaPickResult {
  readonly attachments: ComposeMediaAttachment[];
  readonly failedCount: number;

  constructor(attachments: ComposeMediaAttachment[] = [], failedCount: number = 0) {
    this.attachments = attachments;
    this.failedCount = failedCount;
  }
}

export class ComposeMediaPolicy {
  static readonly MAX_IMAGE_COUNT: number = 9;

  static canSend(text: string, attachmentCount: number, sending: boolean): boolean {
    const length: number = text.trim().length;
    return !sending && length <= 2000 && (length > 0 || attachmentCount > 0) &&
      attachmentCount <= ComposeMediaPolicy.MAX_IMAGE_COUNT;
  }
}
