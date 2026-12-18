/** Local video history and native playback coordination; all times are milliseconds unless named seconds. */
export class VideoProgressConstants {
  static readonly SCREEN_TRANSFER_MS: number = 15000;
  static readonly PICTURE_START_MS: number = 15000;
  static readonly MAX_RECORDS: number = 500;
  static readonly RETENTION_MS: number = 30 * 24 * 60 * 60 * 1000;
  static readonly SAVE_INTERVAL_MS: number = 2000;
  static readonly MAX_ALIASES: number = 8;
  static readonly MAX_POST_ALIASES: number = 3;
  static readonly INPUT_WINDOW_MS: number = 1000;
  static readonly SEEK_TIMEOUT_MS: number = 5000;
  static readonly SEEK_MATCH_SECONDS: number = 1;
  static readonly POSITION_EPSILON_SECONDS: number = 0.1;
}
