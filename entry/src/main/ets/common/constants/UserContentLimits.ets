export class UserContentLimits {
  static readonly MAX_DRAFT_ACCOUNTS: number = 10;
  static readonly MAX_DRAFT_IMAGE_BYTES: number = 20 * 1024 * 1024;
  static readonly SEARCH_HISTORY_COUNT: number = 20;
  static readonly SEARCH_KEYWORD_LENGTH: number = 200;
  static readonly DRAFT_AUTOSAVE_MS: number = 500;
  static readonly MESSAGE_BACKFILL_MAX_PAGES: number = 5;
  static readonly MESSAGE_REFRESH_MS: number = 30000;
  static readonly MESSAGE_REFRESH_MAX_READS: number = 20;
}
