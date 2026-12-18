export class ComposeAssistLimits {
  static readonly SEARCH_DELAY_MS: number = 300;
  static readonly EMOTION_TTL_MS: number = 24 * 60 * 60 * 1000;
  static readonly EMOTION_RETRY_MS: number = 60 * 1000;
  static readonly CACHE_MAX_BYTES: number = 2 * 1024 * 1024;
  static readonly MAX_SEARCH_PAGES: number = 20;
}
