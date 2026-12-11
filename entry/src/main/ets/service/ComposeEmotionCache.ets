import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { ComposeAssistItem } from '../model/ComposeAssistModels';
import { ComposeAssistLimits } from '../common/constants/ComposeAssistLimits';
import { UserContentLimits } from '../common/constants/UserContentLimits';
import { ComposeAssistParser } from './ComposeAssistParser';

export class ComposeEmotionRecord {
  accountId: string = '';
  updatedAt: number = 0;
  items: ComposeAssistItem[] = [];
}
export interface ComposeEmotionStorage {
  read(accountId: string): ComposeEmotionRecord;
  write(record: ComposeEmotionRecord): void;
}
export class ComposeEmotionCache implements ComposeEmotionStorage {
  private store: preferences.Preferences | undefined = undefined;
  initialize(context: common.Context): void {
    try { this.store = preferences.getPreferencesSync(context, { name: 'weilan_compose_emotions_v1' }); } catch (_) {}
  }
  static decode(content: string): ComposeEmotionRecord[] {
    try {
      if (content.length * 3 > ComposeAssistLimits.CACHE_MAX_BYTES) { return []; }
      const records: ComposeEmotionRecord[] = JSON.parse(content) as ComposeEmotionRecord[];
      if (!Array.isArray(records)) { return []; }
      return records.filter((record: ComposeEmotionRecord): boolean => record !== null && typeof record === 'object' &&
        typeof record.accountId === 'string' && Number.isFinite(record.updatedAt) && Array.isArray(record.items))
        .slice(0, UserContentLimits.MAX_DRAFT_ACCOUNTS).map((record: ComposeEmotionRecord): ComposeEmotionRecord => {
          record.items = record.items.filter((item: ComposeAssistItem): boolean => item !== null && typeof item === 'object' &&
            typeof item.title === 'string' && typeof item.insertion === 'string' && /^\[[^\[\]<>\r\n]+\]$/.test(item.insertion) &&
            typeof item.imageUrl === 'string' && ComposeAssistParser.emotionImage(item.imageUrl).length > 0 &&
            typeof item.category === 'string' && typeof item.id === 'string');
          return record;
        });
    } catch (_) { return []; }
  }
  private records(): ComposeEmotionRecord[] {
    try { return ComposeEmotionCache.decode(this.store?.getSync('records', '[]') as string ?? '[]'); }
    catch (_) { return []; }
  }
  read(accountId: string): ComposeEmotionRecord {
    const record: ComposeEmotionRecord | undefined = this.records().find((item: ComposeEmotionRecord): boolean => item.accountId === accountId);
    if (record === undefined) { return new ComposeEmotionRecord(); }
    return record;
  }
  write(record: ComposeEmotionRecord): void {
    if (record.accountId.length === 0 || record.items.length === 0) { return; }
    const records: ComposeEmotionRecord[] = [record].concat(this.records().filter((item: ComposeEmotionRecord): boolean => item.accountId !== record.accountId))
      .slice(0, UserContentLimits.MAX_DRAFT_ACCOUNTS);
    while (records.length > 1 && JSON.stringify(records).length * 3 > ComposeAssistLimits.CACHE_MAX_BYTES) { records.pop(); }
    const content: string = JSON.stringify(records);
    if (content.length * 3 > ComposeAssistLimits.CACHE_MAX_BYTES) { return; }
    try { this.store?.putSync('records', content); this.store?.flushSync(); } catch (_) {}
  }
}
