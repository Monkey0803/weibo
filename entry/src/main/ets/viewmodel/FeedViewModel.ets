import { HomeFeedPreference } from '../common/constants/SettingsConstants';
import { ApiFailureKind } from '../model/WeiboModels';
import { CursorHistory } from '../service/CursorHistory';
import { readingStore, ReadingStore } from '../service/ReadingStore';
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
  @Trace failureKind: ApiFailureKind = ApiFailureKind.NONE;
  @Trace errorMessage: string = '';
  @Trace authRequired: boolean = false;
  @Trace loadMoreErrorMessage: string = '';
  @Trace loadMoreAuthRequired: boolean = false;
  @Trace loadMoreFailed: boolean = false;
  @Trace loadMoreFailure: Result<PageResult<WeiboPost>> | undefined = undefined;
  @Trace previousAnchor: string = '';
  @Trace previousHead: string = '';
  firstVisible: string = '';
  @Trace resetSequence: number = 0;
  page: number = 1;
  readonly cursors = new CursorHistory();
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

  private readonly reading?: ReadingStore;

  constructor(repository: FeedRepository = weiboRepository, reading?: ReadingStore) {
    this.reading = reading;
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

  async startHome(preference?: string, loggedIn?: boolean): Promise<void> {
    // 手动选择、刷新和首次加载都会同步标记 visited，后到的恢复结果不再切换分类。
    if (this.hot.visited || this.following.visited || preference === undefined) {
      return;
    }
    const following = preference === HomeFeedPreference.FOLLOWING;
    if (following && loggedIn === undefined) {
      return;
    }
    await this.select(following && loggedIn ? FeedKind.FOLLOWING : FeedKind.HOT);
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
    const cacheGeneration = this.reading?.cacheGeneration;
    const oldHead = timeline.posts[0]?.id ?? '';
    const saved = kind === FeedKind.HOT ? this.reading?.data.hotAnchor : this.reading?.data.followingAnchor;
    const anchor = timeline.firstVisible || saved || oldHead;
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
      timeline.previousHead = kind === FeedKind.FOLLOWING ? oldHead : '';
      timeline.previousAnchor = anchor;
      timeline.firstVisible = timeline.posts[0]?.id ?? '';
      if (this.reading && this.reading.cacheGeneration === cacheGeneration) {
        this.reading.cacheFeed(timeline.posts, kind === FeedKind.FOLLOWING);
      }
      timeline.page = 1;
      timeline.cursor = result.data.nextCursor;
      timeline.cursors.reset();
      timeline.cursors.advance(timeline.cursor);
      timeline.hasMore = result.data.hasMore && timeline.cursor !== '0';
      timeline.state = timeline.posts.length > 0 ? LoadState.READY : LoadState.EMPTY;
    } else {
      timeline.errorMessage = result.message;
      timeline.failureKind = FailurePresentation.kind(result);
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
      const advanced = timeline.cursor.length > 0 ? timeline.cursors.advance(timeline.cursor) : kind === FeedKind.HOT;
      timeline.hasMore = result.data.hasMore && newPostCount > 0 && timeline.cursor !== '0' && advanced;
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

  savePositions(): void {
    if (!this.reading?.data.enabled) { return; }
    this.reading.savePositions(this.hot.firstVisible || this.reading.data.hotAnchor,
      this.following.firstVisible || this.reading.data.followingAnchor);
  }

  setAccount(userId: string): void {
    if (this.accountId === userId) {
      return;
    }
    this.savePositions();
    this.accountId = userId;
    this.reading?.setAccount(userId);
    this.clearProtected();
    const hot: FeedTimelineState = this.hot;
    const retained: WeiboPost[] = hot.posts.map((post: WeiboPost): WeiboPost => this.publicPost(post));
    const offset: number = hot.scrollOffsetVp;
    this.resetTimeline(hot);
    hot.posts = retained;
    hot.scrollOffsetVp = offset;
    if (hot.visited && this.kind === FeedKind.HOT) {
      this.refresh(FeedKind.HOT);
    }
  }

  // 白名单复制公共字段，避免修改详情页仍在使用的对象或携带旧账号的互动状态。
  private publicPost(post: WeiboPost): WeiboPost {
    const copy: WeiboPost = new WeiboPost();
    copy.id = post.id;
    copy.mid = post.mid;
    copy.text = post.text;
    copy.textEntities = post.textEntities;
    copy.createdAt = post.createdAt;
    copy.source = post.source;
    copy.repostsCount = post.repostsCount;
    copy.commentsCount = post.commentsCount;
    copy.likesCount = post.likesCount;
    copy.isLongText = post.isLongText;
    copy.fullTextUnavailable = post.fullTextUnavailable;
    copy.unavailable = post.unavailable;
    copy.media = post.media;
    copy.user.id = post.user.id;
    copy.user.name = post.user.name;
    copy.user.avatarUrl = post.user.avatarUrl;
    copy.user.description = post.user.description;
    copy.user.descriptionEntities = post.user.descriptionEntities;
    copy.user.followersCount = post.user.followersCount;
    copy.user.followingCount = post.user.followingCount;
    copy.user.statusesCount = post.user.statusesCount;
    copy.user.verified = post.user.verified;
    copy.user.location = post.user.location;
    copy.user.verifiedReason = post.user.verifiedReason;
    copy.user.ipLocation = post.user.ipLocation;
    copy.user.birthday = post.user.birthday;
    copy.user.joinedAt = post.user.joinedAt;
    if (post.repost) { copy.repost = this.publicPost(post.repost); }
    return copy;
  }

  clearProtected(): void {
    this.resetTimeline(this.following);
  }

  private resetTimeline(timeline: FeedTimelineState): void {
    timeline.requestSequence += 1;
    timeline.posts = [];
    timeline.previousHead = '';
    timeline.previousAnchor = '';
    timeline.firstVisible = '';
    timeline.loadingMore = false;
    timeline.refreshing = false;
    timeline.state = LoadState.IDLE;
    timeline.hasMore = false;
    timeline.page = 1;
    timeline.cursors.reset();
    timeline.cursor = '';
    timeline.errorMessage = '';
    timeline.authRequired = false;
    timeline.loadMoreErrorMessage = '';
    timeline.loadMoreFailure = undefined;
    timeline.loadMoreAuthRequired = false;
    timeline.loadMoreFailed = false;
    timeline.scrollOffsetVp = 0;
    if (timeline === this.following) { timeline.resetSequence += 1; }
  }

  private merge(current: WeiboPost[], incoming: WeiboPost[]): WeiboPost[] {
    return ListMerge.appendUnique<WeiboPost>(current, incoming,
      (post: WeiboPost): string => post.id);
  }
}

export const feedViewModel: FeedViewModel = new FeedViewModel(undefined, readingStore);
