/** 图片缓存与解码预算；与 UI 尺寸资源无关。 */
export class ImageCacheLimits {
  static readonly TILE_STEP_PX: number = 120;
  static readonly TILE_LIMIT_PX: number = 720;
  static readonly PREVIEW_SIDE_STEP_PX: number = 240;
  static readonly PREVIEW_SIDE_MIN_PX: number = 720;
  static readonly VALIDATION_SIDE_PX: number = 1;
  static readonly MAX_FILE_BYTES: number = 64 * 1024 * 1024;
  static readonly PREVIEW_BYTES: number = 24 * 1024 * 1024;
  static readonly ACTIVE_BYTES: number = 48 * 1024 * 1024;
  static readonly FAILURE_MS: number = 30000;
  static readonly CONCURRENT: number = 2;
  static readonly QUEUED: number = 32;
  static readonly LONG_RATIO: number = 3;
  static readonly MAX_SCALE: number = 5;
}
