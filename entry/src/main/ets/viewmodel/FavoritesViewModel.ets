import { ApiFailureKind, LoadState, PageResult, Result, WeiboPost } from '../model/WeiboModels';
import { weiboRepository } from '../service/WeiboRepository';
import { WeiboSession } from '../service/WeiboSession';
import { ListMerge } from '../service/ListMerge';
import { FailurePresentation } from '../service/FailurePresentation';

export interface FavoritesRepository {
  favorites(accountId: string, page: number): Promise<Result<PageResult<WeiboPost>>>;
}
@ObservedV2
export class FavoritesViewModel {
  @Trace posts: WeiboPost[] = [];
  @Trace state: LoadState = LoadState.IDLE;
  @Trace refreshing: boolean = false;
  @Trace loadingMore: boolean = false;
  @Trace hasMore: boolean = false;
  @Trace failureKind: ApiFailureKind = ApiFailureKind.NONE;
  @Trace authRequired: boolean = false;
  @Trace errorMessage: ResourceStr = '';
  @Trace loadMoreErrorMessage: ResourceStr = '';
  @Trace loadMoreFailed: boolean = false;
  private accountId: string = '';
  private page: number = 1;
  private sequence: number = 0;
  private generation: number = 0;
  private readonly repository: FavoritesRepository;
  constructor(repository: FavoritesRepository = weiboRepository) { this.repository = repository; }

  async load(accountId: string): Promise<void> {
    const sequence: number = ++this.sequence;
    if (accountId !== this.accountId) { this.posts = []; }
    this.accountId = accountId;
    this.generation = WeiboSession.generation();
    this.refreshing = this.posts.length > 0;
    this.state = LoadState.LOADING; this.loadingMore = false; this.hasMore = false;
    this.errorMessage = ''; this.authRequired = false; this.loadMoreFailed = false; this.loadMoreErrorMessage = '';
    const result: Result<PageResult<WeiboPost>> = await this.repository.favorites(accountId, 1);
    if (!this.current(sequence)) { return; }
    this.refreshing = false;
    if (result.success && result.data) {
      this.posts = ListMerge.appendUnique<WeiboPost>([], result.data.items, (post: WeiboPost): string => post.id);
      this.page = 1; this.hasMore = result.data.hasMore;
      this.state = this.posts.length > 0 ? LoadState.READY : LoadState.EMPTY;
    } else { this.errorMessage = FailurePresentation.message(result); this.failureKind = FailurePresentation.kind(result); this.authRequired = FailurePresentation.requiresLogin(result); this.state = LoadState.ERROR; }
  }

  async loadMore(): Promise<void> {
    if (this.state !== LoadState.READY || this.loadingMore || !this.hasMore) { return; }
    const sequence: number = this.sequence;
    const page: number = this.page + 1;
    this.loadingMore = true; this.loadMoreFailed = false;
    const result: Result<PageResult<WeiboPost>> = await this.repository.favorites(this.accountId, page);
    if (!this.current(sequence)) { return; }
    if (result.success && result.data) {
      const previousCount: number = this.posts.length;
      this.posts = ListMerge.appendUnique<WeiboPost>(this.posts, result.data.items, (post: WeiboPost): string => post.id);
      this.page = page; this.hasMore = result.data.hasMore && this.posts.length > previousCount;
    } else { this.loadMoreFailed = true; this.loadMoreErrorMessage = FailurePresentation.message(result); this.failureKind = FailurePresentation.kind(result); this.authRequired = FailurePresentation.requiresLogin(result); }
    this.loadingMore = false;
  }
  invalidate(): void { this.sequence++; this.loadingMore = false; this.refreshing = false; }
  clear(): void { this.invalidate(); this.posts = []; this.hasMore = false; this.state = LoadState.IDLE; }
  private current(sequence: number): boolean {
    return sequence === this.sequence && this.generation === WeiboSession.generation();
  }
}
