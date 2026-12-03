import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { UserContentLimits } from '../common/constants/UserContentLimits';

export interface SearchHistoryStorage {
  read(accountId: string): string[];
  write(accountId: string, values: string[]): boolean;
}
export class SearchHistoryPreferences implements SearchHistoryStorage {
  private store: preferences.Preferences | undefined = undefined;
  initialize(context: common.Context): void {
    try { this.store = preferences.getPreferencesSync(context, { name: 'weilan_search_history_v1' }); } catch (_) {}
  }
  read(accountId: string): string[] {
    try {
      const parsed: string[] = JSON.parse(this.store?.getSync('account_' + accountId, '[]') as string ?? '[]') as string[];
      return Array.isArray(parsed) ? parsed.filter((item: string): boolean => typeof item === 'string').slice(0, UserContentLimits.SEARCH_HISTORY_COUNT) : [];
    } catch (_) { return []; }
  }
  write(accountId: string, values: string[]): boolean {
    if (this.store === undefined) { return false; }
    try { this.store.putSync('account_' + accountId, JSON.stringify(values)); this.store.flushSync(); return true; }
    catch (_) { return false; }
  }
}
@ObservedV2
export class SearchHistoryStore {
  @Trace items: string[] = [];
  @Trace saveFailed: boolean = false;
  private accountId: string = '';
  private readonly storage: SearchHistoryStorage;
  constructor(storage: SearchHistoryStorage) { this.storage = storage; }
  setAccount(accountId: string): void {
    if (accountId === this.accountId) { return; }
    this.accountId = accountId;
    this.items = accountId.length > 0 ? this.storage.read(accountId) : [];
    this.saveFailed = false;
  }
  add(keyword: string): void {
    const normalized: string = keyword.trim().slice(0, UserContentLimits.SEARCH_KEYWORD_LENGTH);
    if (normalized.length === 0 || this.accountId.length === 0) { return; }
    this.update([normalized].concat(this.items.filter((item: string): boolean => item !== normalized))
      .slice(0, UserContentLimits.SEARCH_HISTORY_COUNT));
  }
  remove(keyword: string): void { this.update(this.items.filter((item: string): boolean => item !== keyword)); }
  clear(): void { this.update([]); }
  private update(items: string[]): void {
    if (this.accountId.length === 0) { return; }
    if (!this.storage.write(this.accountId, items)) { this.saveFailed = true; return; }
    this.items = items; this.saveFailed = false;
  }
}
export const searchHistoryPreferences: SearchHistoryPreferences = new SearchHistoryPreferences();
export const searchHistory: SearchHistoryStore = new SearchHistoryStore(searchHistoryPreferences);
