import { FailurePresentation } from '../service/FailurePresentation';
import { ListMerge } from '../service/ListMerge';
import { FeedKind, LoadState, PageResult, Result, WeiboPost } from '../model/WeiboModels';
import { weiboRepository } from '../service/WeiboRepository';
import { PostTimelineSorter } from '../service/PostTimelineSorter';

export interface FeedRepository {
  feed(kind: FeedKind, page: number, cursor: string): Promise<Result<PageResult<WeiboPost>>>;
}

/** 每个分类独立拥有数据、分页、请求代次与阅读位置。 */
@ObservedV2
export class FeedTimelineState {
  @Trace posts: WeiboPost[] = [];
  @Trace state: LoadState = LoadState.IDLE;
  @Trace visited: boolean = false;
  @Trace loadingMore: boolean = false;
  @Trace refreshing: boolean = false;
  @Trace hasMore: boolean = false;
  @Trace errorMessage: string = '';
  @Trace authRequired: boolean = false;
  @Trace loadMoreErrorMessage: string = '';
  @Trace loadMoreAuthRequired: boolean = false;
  @Trace loadMoreFailed: boolean = false;
  @Trace loadMoreFailure: Result<PageResult<WeiboPost>> | undefined = undefined;
  @Trace resetSequence: number = 0;
  page: number = 1;
  cursor: string = '';
  requestSequence: number = 0;
  // 滚动位置不参与渲染，避免每帧滚动触发列表重建。
  scrollOffsetVp: number = 0;
}

@ObservedV2
export class FeedViewModel {
  @Trace kind: FeedKind = FeedKind.HOT;
  readonly hot: FeedTimelineState = new FeedTimelineState();
  readonly following: FeedTimelineState = new FeedTimelineState();
  private readonly repository: FeedRepository;
  private accountId: string = '';

  constructor(repository: FeedRepository = weiboRepository) {
    this.repository = repository;
  }

  @Computed
  get current(): FeedTimelineState {
    return this.timeline(this.kind);
  }

  // 保留现有调用方读取当前分类的接口。
  get posts(): WeiboPost[] { return this.current.posts; }
  get state(): LoadState { return this.current.state; }
  get loadingMore(): boolean { return this.current.loadingMore; }
  get refreshing(): boolean { return this.current.refreshing; }
  get hasMore(): boolean { return this.current.hasMore; }
  get errorMessage(): string { return this.current.errorMessage; }
  get authRequired(): boolean { return this.current.authRequired; }
  get loadMoreErrorMessage(): string { return this.current.loadMoreErrorMessage; }
  get loadMoreAuthRequired(): boolean { return this.current.loadMoreAuthRequired; }
  get loadMoreFailed(): boolean { return this.current.loadMoreFailed; }

  timeline(kind: FeedKind): FeedTimelineState {
    return kind === FeedKind.FOLLOWING ? this.following : this.hot;
  }

  async select(kind: FeedKind): Promise<void> {
    this.kind = kind;
    await this.ensureLoaded(kind);
  }

  async ensureLoaded(kind: FeedKind = this.kind): Promise<void> {
    const timeline: FeedTimelineState = this.timeline(kind);
    timeline.visited = true;
    if (timeline.state === LoadState.IDLE) {
      await this.refresh(kind);
    }
  }

  async refresh(kind: FeedKind = this.kind): Promise<void> {
    const timeline: FeedTimelineState = this.timeline(kind);
    const sequence: number = ++timeline.requestSequence;
    timeline.visited = true;
    timeline.loadingMore = false;
    timeline.refreshing = timeline.posts.length > 0;
    timeline.state = LoadState.LOADING;
    timeline.errorMessage = '';
    timeline.authRequired = false;
    timeline.loadMoreErrorMessage = '';
    timeline.loadMoreFailure = undefined;
    timeline.loadMoreAuthRequired = false;
    timeline.loadMoreFailed = false;
    const result: Result<PageResult<WeiboPost>> = await this.repository.feed(kind, 1, '');
    if (sequence !== timeline.requestSequence) {
      return;
    }
    if (result.success && result.data) {
      timeline.posts = kind === FeedKind.FOLLOWING ?
        PostTimelineSorter.newestFirst(result.data.items) : result.data.items;
      timeline.page = 1;
      timeline.cursor = result.data.nextCursor;
      timeline.hasMore = result.data.hasMore;
      timeline.state = timeline.posts.length > 0 ? LoadState.READY : LoadState.EMPTY;
    } else {
      timeline.errorMessage = result.message;
      timeline.authRequired = FailurePresentation.requiresLogin(result);
      timeline.state = LoadState.ERROR;
    }
    timeline.refreshing = false;
  }

  async loadMore(kind: FeedKind = this.kind): Promise<void> {
    const timeline: FeedTimelineState = this.timeline(kind);
    if (kind !== this.kind || timeline.loadingMore || !timeline.hasMore || timeline.state !== LoadState.READY) {
      return;
    }
    timeline.loadingMore = true;
    const sequence: number = timeline.requestSequence;
    const cursor: string = timeline.cursor;
    timeline.loadMoreErrorMessage = '';
    timeline.loadMoreFailure = undefined;
    timeline.loadMoreAuthRequired = false;
    timeline.loadMoreFailed = false;
    const nextPage: number = timeline.page + 1;
    const result: Result<PageResult<WeiboPost>> = await this.repository.feed(kind, nextPage, cursor);
    if (sequence !== timeline.requestSequence) {
      return;
    }
    if (result.success && result.data) {
      const merged: WeiboPost[] = kind === FeedKind.FOLLOWING ?
        PostTimelineSorter.mergeNewestFirst(timeline.posts, result.data.items) :
        this.merge(timeline.posts, result.data.items);
      const newPostCount: number = merged.length - timeline.posts.length;
      if (newPostCount > 0) {
        timeline.posts = merged;
      }
      timeline.page = nextPage;
      timeline.cursor = result.data.nextCursor;
      timeline.hasMore = kind === FeedKind.FOLLOWING ?
        result.data.hasMore && newPostCount > 0 && timeline.cursor !== cursor : result.data.hasMore;
    } else {
      timeline.loadMoreFailed = true;
      timeline.loadMoreErrorMessage = result.message;
      timeline.loadMoreAuthRequired = FailurePresentation.requiresLogin(result);
      timeline.loadMoreFailure = result;
    }
    timeline.loadingMore = false;
  }

  rememberScrollOffset(kind: FeedKind, offsetVp: number): void {
    this.timeline(kind).scrollOffsetVp = Number.isFinite(offsetVp) ? Math.max(0, offsetVp) : 0;
  }

  setAccount(userId: string): void {
    if (this.accountId === userId) {
      return;
    }
    this.accountId = userId;
    this.clearProtected();
  }

  clearProtected(): void {
    const timeline: FeedTimelineState = this.following;
    timeline.requestSequence += 1;
    timeline.posts = [];
    timeline.loadingMore = false;
    timeline.refreshing = false;
    timeline.state = LoadState.IDLE;
    timeline.hasMore = false;
    timeline.page = 1;
    timeline.cursor = '';
    timeline.errorMessage = '';
    timeline.authRequired = false;
    timeline.loadMoreErrorMessage = '';
    timeline.loadMoreFailure = undefined;
    timeline.loadMoreAuthRequired = false;
    timeline.loadMoreFailed = false;
    timeline.scrollOffsetVp = 0;
    timeline.resetSequence += 1;
  }

  private merge(current: WeiboPost[], incoming: WeiboPost[]): WeiboPost[] {
    return ListMerge.appendUnique<WeiboPost>(current, incoming,
      (post: WeiboPost): string => post.id);
  }
}

export const feedViewModel: FeedViewModel = new FeedViewModel();
