const IMAGE_MAX_BYTES: number = 64 * 1024 * 1024;
const VIDEO_MAX_BYTES: number = 500 * 1024 * 1024;

export enum MediaActionKind {
  IMAGE = 0,
  VIDEO = 1
}

export enum MediaActionStage {
  IDLE = 0,
  CONNECTING = 1,
  DOWNLOADING = 2,
  FAILED = 3
}

/** 媒体动作的纯策略，便于在不发起网络请求的情况下验证格式与体积限制。 */
export class MediaActionPolicy {
  static maxBytes(kind: MediaActionKind): number {
    return kind === MediaActionKind.IMAGE ? IMAGE_MAX_BYTES : VIDEO_MAX_BYTES;
  }

  static extension(url: string, kind: MediaActionKind): string {
    const clean: string = url.split('?')[0].toLowerCase();
    const extensions: string[] = kind === MediaActionKind.IMAGE
      ? ['jpg', 'jpeg', 'png', 'gif', 'webp', 'heic'] : ['mp4', 'mov', 'm4v', 'webm'];
    for (let index: number = 0; index < extensions.length; index += 1) {
      if (clean.endsWith('.' + extensions[index])) {
        return extensions[index];
      }
    }
    return kind === MediaActionKind.IMAGE ? 'jpg' : 'mp4';
  }

  static acceptsContentType(contentType: string, kind: MediaActionKind): boolean {
    const normalized: string = contentType.toLowerCase();
    if (normalized.length === 0 || normalized.includes('octet-stream')) {
      return true;
    }
    return kind === MediaActionKind.IMAGE ? normalized.startsWith('image/') : normalized.startsWith('video/');
  }
}

export class MediaActionResult {
  readonly success: boolean;
  readonly cancelled: boolean;
  readonly path: string;
  readonly fileName: string;
  readonly saved: number;
  readonly message: string;

  constructor(success: boolean, cancelled: boolean = false, path: string = '', fileName: string = '',
    message: string = '', saved: number = 0) {
    this.saved = saved;
    this.success = success;
    this.cancelled = cancelled;
    this.path = path;
    this.fileName = fileName;
    this.message = message;
  }
}
