import { WeiboSession } from '../service/WeiboSession';
import { LoadState, PageResult, Result, SearchKind, WeiboPost } from '../model/WeiboModels';
import { weiboRepository } from '../service/WeiboRepository';
import { PostTimelineSorter } from '../service/PostTimelineSorter';
import { SearchPostMatcher } from '../service/SearchPostMatcher';
import { TopicPostMatcher } from '../service/TopicPostMatcher';

export interface SearchRepository {
  search(keyword: string, page: number, kind: SearchKind): Promise<Result<PageResult<WeiboPost>>>;
}

@ObservedV2
export class SearchViewModel {
  private static readonly SEARCH_PAGE_BATCH_SIZE: number = 3;
  @Trace query: string = '';
  @Trace focused: boolean = false;
  @Trace keyword: string = '';
  @Trace posts: WeiboPost[] = [];
  @Trace state: LoadState = LoadState.IDLE;
  @Trace loadingMore: boolean = false;
  @Trace hasMore: boolean = false;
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

  constructor(repository: SearchRepository = weiboRepository) {
    this.repository = repository;
  }

  setAccount(accountId: string): void {
    if (accountId === this.accountId && this.sessionGeneration === WeiboSession.generation()) { return; }
    this.accountId = accountId;
    this.invalidate();
  }

  invalidate(): void {
    this.requestSequence++;
    this.sessionGeneration = WeiboSession.generation();
    this.posts = [];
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

  async search(keyword: string): Promise<void> {
    if (this.sessionGeneration !== WeiboSession.generation()) { this.invalidate(); }
    const normalized: string = keyword.trim();
    if (normalized.length === 0) {
      return;
    }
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
          this.state = LoadState.ERROR;
        } else {
          this.loadMoreFailed = true;
          this.loadMoreErrorMessage = result.message;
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

  async selectKind(kind: SearchKind): Promise<void> {
    if (this.kind === kind) {
      return;
    }
    this.kind = kind;
    if (this.keyword.length > 0) {
      await this.search(this.keyword);
    }
  }

  private merge(current: WeiboPost[], incoming: WeiboPost[]): WeiboPost[] {
    const merged: WeiboPost[] = current.slice();
    const ids: Set<string> = new Set<string>();
    current.forEach((post: WeiboPost) => ids.add(post.id));
    incoming.forEach((post: WeiboPost) => {
      if (!ids.has(post.id)) {
        ids.add(post.id);
        merged.push(post);
      }
    });
    return merged;
  }
}

export const searchViewModel: SearchViewModel = new SearchViewModel();
