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
  private revision: number = 0;
  private accountId: string = '';
  private readonly storage: SearchHistoryStorage;
  constructor(storage: SearchHistoryStorage) { this.storage = storage; }
  setAccount(accountId: string): void {
    if (accountId === this.accountId) { return; }
    this.revision++;
    this.accountId = accountId;
    this.items = accountId.length > 0 ? this.storage.read(accountId) : [];
    this.saveFailed = false;
  }
  suggestions(query: string): string[] {
    const term = query.trim().toLowerCase();
    return term.length === 0 ? this.items : this.items.filter((item: string): boolean =>
      item.toLowerCase().includes(term));
  }

  add(keyword: string): void {
    const normalized: string = keyword.trim().slice(0, UserContentLimits.SEARCH_KEYWORD_LENGTH);
    if (normalized.length === 0 || this.accountId.length === 0) { return; }
    this.update([normalized].concat(this.items.filter((item: string): boolean => item !== normalized))
      .slice(0, UserContentLimits.SEARCH_HISTORY_COUNT));
  }
  remove(keyword: string): void { this.update(this.items.filter((item: string): boolean => item !== keyword)); }
  get version(): number { return this.revision; }

  clear(expectedVersion: number = this.revision): void {
    if (expectedVersion === this.revision) { this.update([]); }
  }
  private update(items: string[]): void {
    if (this.accountId.length === 0) { return; }
    if (!this.storage.write(this.accountId, items)) { this.saveFailed = true; return; }
    this.revision++;
    this.items = items; this.saveFailed = false;
  }
}
export const searchHistoryPreferences: SearchHistoryPreferences = new SearchHistoryPreferences();
export const searchHistory: SearchHistoryStore = new SearchHistoryStore(searchHistoryPreferences);
