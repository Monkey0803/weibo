import { ListMerge } from '../service/ListMerge';
import { ComposeAssistItem, ComposeAssistKind, ComposeAssistPage } from '../model/ComposeAssistModels';
import { ApiFailureKind, PageResult, Result, WeiboUser } from '../model/WeiboModels';
import { weiboRepository } from '../service/WeiboRepository';
import { WeiboSession } from '../service/WeiboSession';
import { accountManager } from '../service/AccountManager';
import { ComposeEmotionRecord, ComposeEmotionStorage } from '../service/ComposeEmotionCache';
import { SocialEmotionCatalog, socialEmotionCatalog } from '../service/SocialEmotionCatalog';
import { ComposeAssistLimits } from '../common/constants/ComposeAssistLimits';
import { UserContentLimits } from '../common/constants/UserContentLimits';
import { FailurePresentation } from '../service/FailurePresentation';

export interface ComposeAssistRepository {
  searchUsers(keyword: string, page: number): Promise<Result<PageResult<WeiboUser>>>;
  searchComposeTopics(keyword: string, page: number): Promise<Result<ComposeAssistPage>>;
  composeEmotions(): Promise<Result<ComposeAssistPage>>;
}
@ObservedV2
export class ComposeAssistViewModel {
  @Trace kind: ComposeAssistKind = ComposeAssistKind.NONE;
  @Trace keyword: string = '';
  @Trace items: ComposeAssistItem[] = [];
  @Trace loading: boolean = false;
  @Trace hasMore: boolean = false;
  @Trace error: ResourceStr = '';
  @Trace cached: boolean = false;
  @Trace requiresLogin: boolean = false;
  @Trace category: string = '';
  @Trace categories: string[] = [];
  private page: number = 0;
  private sequence: number = 0;
  private account: string = '';
  private generation: number = 0;
  private timer: number | undefined = undefined;
  private readonly repository: ComposeAssistRepository;
  private readonly storage?: ComposeEmotionStorage;
  private readonly emotionCatalog: SocialEmotionCatalog;
  constructor(storage?: ComposeEmotionStorage, repository: ComposeAssistRepository = weiboRepository,
    emotionCatalog: SocialEmotionCatalog = socialEmotionCatalog) {
    this.storage = storage; this.repository = repository; this.emotionCatalog = emotionCatalog;
  }
  close(): void {
    this.sequence++;
    if (this.timer !== undefined) { clearTimeout(this.timer); this.timer = undefined; }
    this.kind = ComposeAssistKind.NONE; this.loading = false;
    this.items = []; this.error = ''; this.keyword = ''; this.hasMore = false; this.categories = []; this.category = ''; this.cached = false; this.requiresLogin = false;
  }
  open(kind: ComposeAssistKind): void {
    this.close(); this.kind = kind;
    this.account = accountManager.activeUserId; this.generation = WeiboSession.generation(); this.page = 0;
    if (kind === ComposeAssistKind.EMOTIONS) {
      if (this.storage === undefined) {
        this.showSavedEmotions(this.emotionCatalog.items);
        if (this.emotionCatalog.needsRefresh()) { this.load(); }
        return;
      }
      let record: ComposeEmotionRecord = new ComposeEmotionRecord();
      try { record = this.storage.read(this.account); } catch (_) {}
      this.showSavedEmotions(record.items);
      if (record.items.length === 0 || Date.now() - record.updatedAt >= ComposeAssistLimits.EMOTION_TTL_MS) { this.load(); }
    }
  }
  search(keyword: string): void {
    if (this.kind !== ComposeAssistKind.USERS && this.kind !== ComposeAssistKind.TOPICS) { return; }
    this.sequence++; this.loading = false; this.items = []; this.error = ''; this.hasMore = false; this.page = 0;
    this.keyword = keyword.slice(0, UserContentLimits.SEARCH_KEYWORD_LENGTH);
    if (this.timer !== undefined) { clearTimeout(this.timer); }
    this.timer = undefined;
    if (this.keyword.trim().length === 0) { return; }
    this.timer = setTimeout((): void => { this.timer = undefined; this.load(); }, ComposeAssistLimits.SEARCH_DELAY_MS);
  }
  private valid(sequence: number): boolean {
    return sequence === this.sequence && this.kind !== ComposeAssistKind.NONE &&
      this.account === accountManager.activeUserId && this.generation === WeiboSession.generation();
  }
  visibleItems(): ComposeAssistItem[] {
    return this.kind === ComposeAssistKind.EMOTIONS ? this.items.filter((item: ComposeAssistItem): boolean => item.category === this.category) : this.items;
  }
  private showSavedEmotions(items: ComposeAssistItem[]): void {
    this.items = items.filter((item: ComposeAssistItem): boolean => item.selectable);
    this.cached = this.items.length > 0;
    this.updateCategories();
  }
  private updateCategories(): void {
    const names: string[] = [];
    this.items.forEach((item: ComposeAssistItem): void => { if (!names.includes(item.category)) { names.push(item.category); } });
    this.categories = names;
    if (!names.includes(this.category)) { this.category = names[0] ?? ''; }
  }
  async loadMore(): Promise<void> {
    if ((this.kind !== ComposeAssistKind.USERS && this.kind !== ComposeAssistKind.TOPICS) ||
      this.loading || !this.hasMore || this.items.length === 0 || this.error !== '' || this.requiresLogin ||
      !this.valid(this.sequence)) { return; }
    await this.load();
  }

  async load(): Promise<void> {
    if (this.loading || this.kind === ComposeAssistKind.NONE || this.page >= ComposeAssistLimits.MAX_SEARCH_PAGES ||
      (this.kind !== ComposeAssistKind.EMOTIONS && this.keyword.trim().length === 0)) { return; }
    const sequence: number = ++this.sequence;
    const nextPage: number = this.page + 1;
    this.loading = true; this.error = ''; this.requiresLogin = false;
    try {
      let result: Result<ComposeAssistPage>;
      if (this.kind === ComposeAssistKind.USERS) {
        const users: Result<PageResult<WeiboUser>> = await this.repository.searchUsers(this.keyword.trim(), nextPage);
        result = users.success && users.data !== undefined ? Result.ok<ComposeAssistPage>(new ComposeAssistPage(
          users.data.items.map((user: WeiboUser): ComposeAssistItem => new ComposeAssistItem(user.id, user.name, '@' + user.name + ' ', user.avatarUrl)), users.data.hasMore)) :
          Result.fail<ComposeAssistPage>(users.message, users.authRequired, users.failureKind, users.statusCode, '', users.retryAfterMs);
      } else if (this.kind === ComposeAssistKind.TOPICS) {
        result = await this.repository.searchComposeTopics(this.keyword.trim(), nextPage);
      } else {
        result = this.storage === undefined ? await this.emotionCatalog.composeEmotions() : await this.repository.composeEmotions();
      }
      if (!this.valid(sequence)) { return; }
      if (!result.success || result.data === undefined) {
        this.requiresLogin = FailurePresentation.requiresLogin<ComposeAssistPage>(result);
        this.error = FailurePresentation.message<ComposeAssistPage>(result); return;
      }
      const existing: ComposeAssistItem[] = this.kind === ComposeAssistKind.EMOTIONS ? [] : this.items;
      const incoming: ComposeAssistItem[] = result.data.items.filter((item: ComposeAssistItem): boolean =>
        (this.kind !== ComposeAssistKind.EMOTIONS || item.selectable) &&
        !existing.some((old: ComposeAssistItem): boolean => old.id === item.id));
      this.items = ListMerge.appendUnique<ComposeAssistItem>(existing, incoming, (item: ComposeAssistItem): string => item.id);
      this.page = nextPage; this.hasMore = result.data.hasMore && incoming.length > 0 && nextPage < ComposeAssistLimits.MAX_SEARCH_PAGES;
      if (this.kind === ComposeAssistKind.EMOTIONS) {
        this.cached = false; this.updateCategories();
        const record: ComposeEmotionRecord = new ComposeEmotionRecord();
        record.accountId = this.account; record.updatedAt = Date.now(); record.items = result.data.items;
        try { this.storage?.write(record); } catch (_) {}
      }
    } catch (_) {
      if (this.valid(sequence)) { this.error = FailurePresentation.message<ComposeAssistPage>(Result.fail<ComposeAssistPage>('', false, ApiFailureKind.NETWORK)); }
    } finally {
      if (this.valid(sequence)) { this.loading = false; }
      else if (sequence === this.sequence) { this.close(); }
    }
  }
}
