import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { VideoProgressStorage } from './VideoProgressService';

/** Separate local-only store; never contains media URLs or credentials. */
export class VideoProgressPreferencesStorage implements VideoProgressStorage {
  private context: common.Context;
  private store: preferences.Preferences | undefined = undefined;
  constructor(context: common.Context) { this.context = context; }
  async load(): Promise<string> {
    try {
      this.store = await preferences.getPreferences(this.context, 'weilan_video_progress_v1');
      return this.store.getSync('history', '') as string;
    } catch (error) {
      console.error('VideoProgressPreferencesStorage.load failed');
      throw error as Error;
    }
  }
  async save(value: string): Promise<void> {
    try {
      if (this.store === undefined) {
        this.store = await preferences.getPreferences(this.context, 'weilan_video_progress_v1');
      }
      this.store.putSync('history', value);
      await this.store.flush();
    } catch (error) {
      console.error('VideoProgressPreferencesStorage.save failed');
      throw error as Error;
    }
  }
}
