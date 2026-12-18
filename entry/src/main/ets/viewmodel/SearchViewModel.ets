import { FailurePresentation } from '../service/FailurePresentation';
import { ApiFailureKind } from '../model/WeiboModels';
import { SearchRepository } from '../service/SearchRepositoryContract';
import { searchHistory, SearchHistoryStore } from '../service/SearchHistoryStore';
import { ListMerge } from '../service/ListMerge';
import { WeiboSession } from '../service/WeiboSession';
import { LoadState, PageResult, Result, SearchKind, WeiboPost, WeiboUser } from '../model/WeiboModels';
import { weiboRepository } from '../service/WeiboRepository';
import { PostTimelineSorter } from '../service/PostTimelineSorter';
import { SearchPostMatcher } from '../service/SearchPostMatcher';
import { TopicPostMatcher } from '../service/TopicPostMatcher';

export { SearchRepository } from '../service/SearchRepositoryContract';

@ObservedV2
export class SearchViewModel {
  private static readonly SEARCH_PAGE_BATCH_SIZE: number = 3;
  @Trace query: string = '';
  @Trace focused: boolean = false;
  @Trace keyword: string = '';
  @Trace users: WeiboUser[] = [];
  @Trace posts: WeiboPost[] = [];
  @Trace state: LoadState = LoadState.IDLE;
  @Trace loadingMore: boolean = false;
  @Trace hasMore: boolean = false;
  @Trace failureKind: ApiFailureKind = ApiFailureKind.NONE;
  @Trace moreKind: ApiFailureKind = ApiFailureKind.NONE;
  @Trace errorMessage: string = '';
  @Trace loadMoreErrorMessage: string = '';
  @Trace loadMoreFailed: boolean = false;
  @Trace showingPreviousResults: boolean = false;
  @Trace kind: SearchKind = SearchKind.COMPREHENSIVE;
  @Trace exactTopic: string = '';
  @Trace manualMoreRequired: boolean = false;
  private accountId: string = '';
  private sessionGeneration: number = WeiboSession.generation();
  private page: number = 1;
  private requestSequence: number = 0;
  private readonly repository: SearchRepository;

  private readonly history: SearchHistoryStore | undefined;
  constructor(repository: SearchRepository = weiboRepository, history?: SearchHistoryStore) {
    this.repository = repository; this.history = history;
  }

  setAccount(accountId: string): void {
    if (accountId === this.accountId && this.sessionGeneration === WeiboSession.generation()) { return; }
    if (accountId !== this.accountId) { this.query = ''; }
    this.accountId = accountId;
    this.history?.setAccount(accountId);
    this.invalidate();
  }

  invalidate(): void {
    this.requestSequence++;
    this.sessionGeneration = WeiboSession.generation();
    this.posts = [];
    this.users = [];
    this.keyword = '';
    this.page = 1;
    this.state = LoadState.IDLE;
    this.loadingMore = false;
    this.hasMore = false;
    this.errorMessage = '';
    this.loadMoreErrorMessage = '';
    this.loadMoreFailed = false;
    this.showingPreviousResults = false;
    this.manualMoreRequired = false;
  }

  updateQuery(value: string): void {
    if (value.trim().length === 0 || (this.keyword.length > 0 && value.trim() !== this.keyword)) {
      this.invalidate();
    }
    this.query = value;
  }

  async search(keyword: string): Promise<void> {
    if (this.sessionGeneration !== WeiboSession.generation()) { this.invalidate(); }
    const normalized: string = keyword.trim();
    if (normalized.length === 0) {
      return;
    }
    this.query = keyword;
    this.history?.add(normalized);
    const sequence: number = ++this.requestSequence;
    this.showingPreviousResults = this.posts.length > 0 && normalized !== this.keyword;
    this.keyword = normalized;
    this.state = LoadState.LOADING;
    this.errorMessage = '';
    this.loadMoreErrorMessage = '';
    this.loadMoreFailed = false;
    this.loadingMore = false;
    this.manualMoreRequired = false;
    this.hasMore = false;
    await this.searchFilteredBatch(sequence, 1, true);
  }

  async loadMore(): Promise<void> {
    if (this.sessionGeneration !== WeiboSession.generation()) { this.invalidate(); return; }
    if (this.loadingMore || !this.hasMore || this.manualMoreRequired || this.keyword.length === 0) {
      return;
    }
    const sequence: number = this.requestSequence;
    this.loadingMore = true;
    this.loadMoreErrorMessage = '';
    this.loadMoreFailed = false;
    const nextPage: number = this.page + 1;
    await this.searchFilteredBatch(sequence, nextPage, false);
  }

  async continueFilteredSearch(): Promise<void> {
    if (!this.manualMoreRequired || this.loadingMore) {
      return;
    }
    this.manualMoreRequired = false;
    await this.loadMore();
  }

  private async searchFilteredBatch(sequence: number, firstPage: number, initial: boolean): Promise<void> {
    const generation: number = WeiboSession.generation();
    if (this.kind === SearchKind.USERS) { await this.searchUserPage(sequence, firstPage, initial); return; }
    let collected: WeiboPost[] = initial ? [] : this.posts.slice();
    let found: boolean = false;
    for (let offset: number = 0; offset < SearchViewModel.SEARCH_PAGE_BATCH_SIZE; offset += 1) {
      const page: number = firstPage + offset;
      const result: Result<PageResult<WeiboPost>> = await this.repository.search(this.keyword, page, this.kind);
      if (sequence !== this.requestSequence) {
        return;
      }
      if (generation !== WeiboSession.generation()) { this.invalidate(); return; }
      if (!result.success || result.data === undefined) {
        if (initial) {
          this.errorMessage = result.message;
          this.failureKind = FailurePresentation.kind(result);
          this.state = LoadState.ERROR;
        } else {
          this.loadMoreFailed = true;
          this.loadMoreErrorMessage = result.message;
          this.moreKind = FailurePresentation.kind(result);
        }
        this.loadingMore = false;
        return;
      }
      const filtered: WeiboPost[] = this.exactTopic.length > 0 ?
        TopicPostMatcher.filter(result.data.items, this.exactTopic) :
        SearchPostMatcher.filter(result.data.items, this.keyword);
      const before: number = collected.length;
      collected = this.merge(collected, filtered);
      this.page = page;
      this.hasMore = result.data.hasMore;
      found = collected.length > before;
      if (found || !this.hasMore) {
        break;
      }
    }
    this.posts = this.kind === SearchKind.REALTIME ? PostTimelineSorter.newestFirst(collected) : collected;
    this.manualMoreRequired = !found && this.hasMore;
    this.state = this.posts.length > 0 ? LoadState.READY : LoadState.EMPTY;
    this.showingPreviousResults = false;
    this.loadingMore = false;
  }

  private async searchUserPage(sequence: number, page: number, initial: boolean): Promise<void> {
    const generation: number = WeiboSession.generation();
    const result: Result<PageResult<WeiboUser>> = this.repository.searchUsers !== undefined ?
      await this.repository.searchUsers(this.keyword, page) : Result.fail<PageResult<WeiboUser>>('');
    if (sequence !== this.requestSequence || generation !== WeiboSession.generation()) { return; }
    this.loadingMore = false;
    if (result.success && result.data) {
      const previousCount: number = initial ? 0 : this.users.length;
      this.users = ListMerge.appendUnique<WeiboUser>(initial ? [] : this.users, result.data.items, (user: WeiboUser): string => user.id);
      this.posts = []; this.page = page; this.hasMore = result.data.hasMore && this.users.length > previousCount;
      this.state = this.users.length > 0 ? LoadState.READY : LoadState.EMPTY; this.showingPreviousResults = false;
    } else if (initial) {
      this.errorMessage = result.message;
      this.failureKind = FailurePresentation.kind(result);
      this.state = LoadState.ERROR;
    } else {
      this.loadMoreFailed = true;
      this.loadMoreErrorMessage = result.message;
      this.moreKind = FailurePresentation.kind(result);
    }
  }

  async selectKind(kind: SearchKind): Promise<void> {
    if (this.kind === kind) {
      return;
    }
    this.kind = kind;
    this.posts = []; this.users = []; this.showingPreviousResults = false;
    if (this.keyword.length > 0) {
      await this.search(this.keyword);
    }
  }

  private merge(current: WeiboPost[], incoming: WeiboPost[]): WeiboPost[] {
    return ListMerge.appendUnique<WeiboPost>(current, incoming,
      (post: WeiboPost): string => post.id);
  }
}

export const searchViewModel: SearchViewModel = new SearchViewModel(weiboRepository, searchHistory);
