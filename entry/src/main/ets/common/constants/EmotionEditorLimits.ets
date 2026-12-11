export class EmotionEditorLimits {
  static readonly HISTORY_ENTRIES: number = 100;
  static readonly HISTORY_TEXT_UNITS: number = 200000;
  static readonly IMAGE_RETRY_MS: number = 60000;
  static readonly RETAINED_IMAGES: number = 512;
  static readonly MESSAGE_LENGTH: number = 1000;
  static readonly UNBOUNDED_LENGTH: number = Number.MAX_SAFE_INTEGER;
}
