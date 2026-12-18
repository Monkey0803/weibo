import { ReadingStore } from '../service/ReadingStore';
import { CursorHistory } from '../service/CursorHistory';
import { ListMerge } from '../service/ListMerge';
import { PostInteractionReader, PostInteractionStore, PostInteractionRead, postInteractionStore } from '../service/PostInteractionStore';
import { WeiboSession } from '../service/WeiboSession';
import {
  ApiFailureKind,
  CommentLoadMode,
  CommentPageResult,
  LoadState,
  Result,
  WeiboComment,
  WeiboLiveState,
  WeiboMediaKind,
  WeiboPost,
  PostInteractionState
} from '../model/WeiboModels';
import { weiboRepository } from '../service/WeiboRepository';

export enum CommentSubmitOutcome {
  SENT = 0,
  SENT_REFRESH_FAILED = 1,
  RESULT_UNKNOWN = 2,
  FAILED = 3
}

/** 微博分页接口会把“游标已耗尽”包装成 API_REJECTED；这是正常结束，不应展示错误。 */
export function isCommentPageExhausted(result: Result<CommentPageResult>): boolean {
  if (result.failureKind !== ApiFailureKind.API_REJECTED || result.authRequired || result.statusCode >= 400) {
    return false;
  }
  const message: string = result.message.trim().toLowerCase().replace(/[。.!！]+$/, '');
  return ['暂无数据', '没有数据', '暂无更多数据', '没有更多数据', '暂无更多评论', '没有更多评论',
    '已全部加载', 'no data', 'no more data', 'no more comments'].includes(message);
}

export function commentsStateAfterExhaustion(commentCount: number): LoadState {
  return commentCount > 0 ? LoadState.READY : LoadState.EMPTY;
}

export function prepareDetailFallback(initial: WeiboPost): WeiboPost {
  if (initial.isLongText) {
    initial.fullTextUnavailable = true;
  }
  return initial;
}

/** 详情接口可能只返回部分字段；缺失值沿用列表页已经拿到的微博，避免展开页内容退化。 */
export function mergePostDetail(detail: WeiboPost, initial: WeiboPost): WeiboPost {
  if (detail.id.length === 0) {
    detail.id = initial.id;
  }
  if (detail.mid.length === 0) {
    detail.mid = initial.mid;
  }
  if (detail.user.id.length === 0) {
    detail.user.id = initial.user.id;
  }
  if (detail.user.name.length === 0) {
    detail.user.name = initial.user.name;
  }
  if (detail.user.avatarUrl.length === 0) {
    detail.user.avatarUrl = initial.user.avatarUrl;
  }
  if (detail.user.description.length === 0) {
    detail.user.description = initial.user.description;
    detail.user.descriptionEntities = initial.user.descriptionEntities;
  }
  if (detail.text.length === 0) {
    detail.text = initial.text;
  }
  if (detail.createdAt.length === 0) {
    detail.createdAt = initial.createdAt;
  }
  if (detail.source.length === 0) {
    detail.source = initial.source;
  }
  if (!detail.isLongText) {
    detail.isLongText = initial.isLongText;
  }
  if (detail.media.imageUrls.length === 0) {
    detail.media.imageUrls = initial.media.imageUrls;
    detail.media.pictures = initial.media.pictures;
  }
  if (detail.media.videoUrl.length === 0) {
    detail.media.videoUrl = initial.media.videoUrl;
  }
  if (detail.media.videoPosterUrl.length === 0) {
    detail.media.videoPosterUrl = initial.media.videoPosterUrl;
  }
  // 详情接口有时只保留直播流地址，却不再携带直播类型。列表页已经确认是直播时，
  // 将直播语义作为整体保留，避免详情页误走普通视频播放器。
  if (initial.media.kind === WeiboMediaKind.LIVE && detail.media.kind !== WeiboMediaKind.LIVE) {
    detail.media.kind = WeiboMediaKind.LIVE;
    detail.media.pageUrl = initial.media.pageUrl;
    detail.media.pageTitle = initial.media.pageTitle;
    detail.media.liveState = initial.media.liveState;
  } else {
    if (detail.media.kind === WeiboMediaKind.NONE) {
      detail.media.kind = initial.media.kind;
    }
    if (detail.media.pageUrl.length === 0) {
      detail.media.pageUrl = initial.media.pageUrl;
    }
    if (detail.media.pageTitle.length === 0) {
      detail.media.pageTitle = initial.media.pageTitle;
    }
    if (detail.media.liveState === WeiboLiveState.UNKNOWN) {
      detail.media.liveState = initial.media.liveState;
    }
  }
  if (detail.repost === undefined) {
    detail.repost = initial.repost;
  }
  return detail;
}

export interface DetailRepository extends PostInteractionReader {
  postDetail(postId: string): Promise<Result<WeiboPost>>;
  comments(postId: string, mid: string, cursor: string): Promise<Result<CommentPageResult>>;
  createCommentDetail(postId: string, text: string): Promise<Result<WeiboComment>>;
}

@ObservedV2
export class DetailViewModel {
  @Trace post: WeiboPost = new WeiboPost();
  @Trace comments: WeiboComment[] = [];
  @Trace state: LoadState = LoadState.IDLE;
  @Trace commentsState: LoadState = LoadState.IDLE;
  @Trace commentsFailure: Result<CommentPageResult> | undefined = undefined;
  @Trace mutating: boolean = false;
  @Trace errorMessage: string = '';
  @Trace commentsHasMore: boolean = false;
  @Trace commentLoadMode: CommentLoadMode = CommentLoadMode.HOT;
  @Trace loadingMoreComments: boolean = false;
  @Trace loadMoreCommentsError: string = '';
  @Trace loadMoreCommentsFailed: boolean = false;
  @Trace loadMoreCommentsFailure: Result<CommentPageResult> | undefined = undefined;
  lastCommentResult: Result<WeiboComment> = Result.fail<WeiboComment>('');
  private cursor: string = '';
  private readonly cursors = new CursorHistory();
  @Trace manualComments: boolean = false;
  @Trace stalledComments: boolean = false;
  private sequence: number = 0;
  private commentSequence: number = 0;
  private readonly repository: DetailRepository;

  private readonly interactions: PostInteractionStore;

  private readonly reading?: ReadingStore;

  constructor(repository: DetailRepository = weiboRepository, interactions: PostInteractionStore = postInteractionStore,
    reading?: ReadingStore) {
    this.reading = reading;
    this.repository = repository;
    this.interactions = interactions;
  }

  commentsCount(): number { return this.interactions.stateFor(this.post)?.commentsCount ?? this.post.commentsCount; }

  invalidate(): void {
    this.sequence++;
    this.commentSequence++;
    this.mutating = false;
    this.loadingMoreComments = false;
    this.commentsFailure = undefined;
    this.loadMoreCommentsFailure = undefined;
  }

  private current(sequence: number, postId: string, generation: number): boolean {
    return sequence === this.sequence && postId === this.post.id && generation === WeiboSession.generation();
  }

  async load(initial: WeiboPost): Promise<void> {
    this.invalidate();
    const sequence: number = this.sequence;
    const generation: number = WeiboSession.generation();
    this.comments = [];
    this.cursor = '';
    this.commentsHasMore = false;
    const revision = this.reading?.accountRevision;
    this.interactions.stateFor(initial);
    this.post = initial;
    const read: PostInteractionRead = this.interactions.beginRead();
    this.state = LoadState.LOADING;
    const detail: Result<WeiboPost> = await this.repository.postDetail(initial.id);
    if (!this.current(sequence, initial.id, generation)) { return; }
    if (detail.success && detail.data) {
      this.interactions.accept(detail.data, read);
      this.post = mergePostDetail(detail.data, initial);
      if (revision !== undefined) { this.reading?.enrich(this.post, revision); }
      this.state = LoadState.READY;
    } else {
      this.post = prepareDetailFallback(initial);
      this.state = initial.id.length > 0 ? LoadState.READY : LoadState.ERROR;
      this.errorMessage = detail.message;
    }
    await this.loadComments();
  }

  async loadComments(): Promise<void> {
    const sequence: number = this.sequence;
    const comments: number = ++this.commentSequence;
    const postId: string = this.post.id;
    const generation: number = WeiboSession.generation();
    this.loadingMoreComments = false;
    this.commentsState = LoadState.LOADING;
    this.cursors.reset();
    this.commentsHasMore = false;
    this.manualComments = false;
    this.stalledComments = false;
    this.commentsFailure = undefined;
    this.loadMoreCommentsFailure = undefined;
    this.loadMoreCommentsError = '';
    this.loadMoreCommentsFailed = false;
    const result: Result<CommentPageResult> =
      await this.repository.comments(postId, this.post.mid, '');
    if (!this.current(sequence, postId, generation) || comments !== this.commentSequence) { return; }
    if (result.success && result.data) {
      this.comments = result.data.items;
      this.cursor = result.data.nextCursor;
      this.stalledComments = result.data.hasMore && !this.cursors.advance(this.cursor);
      this.commentsHasMore = result.data.hasMore && !this.stalledComments;
      this.manualComments = this.commentsHasMore && this.comments.length === 0;
      this.commentLoadMode = result.data.mode;
      this.commentsState = this.comments.length > 0 ? LoadState.READY : LoadState.EMPTY;
    } else if (isCommentPageExhausted(result)) {
      this.cursor = '';
      this.commentsHasMore = false;
      this.commentsState = commentsStateAfterExhaustion(this.comments.length);
    } else {
      this.errorMessage = result.message;
      this.commentsFailure = result;
      this.commentsState = LoadState.ERROR;
    }
  }

  async loadMoreComments(): Promise<void> {
    if (this.loadingMoreComments || !this.commentsHasMore || this.cursor.length === 0 ||
      (this.commentsState !== LoadState.READY && this.commentsState !== LoadState.EMPTY)) {
      return;
    }
    const sequence: number = this.sequence;
    const comments: number = this.commentSequence;
    const postId: string = this.post.id;
    const generation: number = WeiboSession.generation();
    this.manualComments = false;
    this.loadingMoreComments = true;
    this.loadMoreCommentsError = '';
    this.loadMoreCommentsFailure = undefined;
    this.loadMoreCommentsFailed = false;
    const result: Result<CommentPageResult> =
      await this.repository.comments(postId, this.post.mid, this.cursor);
    if (!this.current(sequence, postId, generation) || comments !== this.commentSequence) { return; }
    if (result.success && result.data) {
      const previous = this.comments.length;
      this.comments = this.mergeComments(this.comments, result.data.items);
      this.cursor = result.data.nextCursor;
      this.stalledComments = result.data.hasMore && !this.cursors.advance(this.cursor);
      this.commentsHasMore = result.data.hasMore && !this.stalledComments;
      this.manualComments = this.commentsHasMore && previous === this.comments.length;
      this.commentsState = commentsStateAfterExhaustion(this.comments.length);
      this.commentLoadMode = result.data.mode;
    } else if (isCommentPageExhausted(result)) {
      this.cursor = '';
      this.commentsHasMore = false;
    } else {
      this.loadMoreCommentsFailed = true;
      this.loadMoreCommentsFailure = result;
      this.loadMoreCommentsError = result.message;
    }
    this.loadingMoreComments = false;
  }

  async createComment(text: string): Promise<CommentSubmitOutcome> {
    if (this.mutating || text.trim().length === 0) {
      return CommentSubmitOutcome.FAILED;
    }
    const sequence: number = this.sequence;
    const postId: string = this.post.id;
    const generation: number = WeiboSession.generation();
    const interaction: PostInteractionState | undefined = this.interactions.beginComment(this.post);
    const target: WeiboPost = this.post;
    if (interaction === undefined) { return CommentSubmitOutcome.FAILED; }
    let succeeded: boolean = false;
    this.mutating = true;
    try {
      const result: Result<WeiboComment> = await this.repository.createCommentDetail(postId, text.trim());
      if (generation === WeiboSession.generation() && result.success && result.data !== undefined && interaction !== undefined) {
        succeeded = true;
        this.interactions.commentSucceeded(target, interaction);
      }
      if (!this.current(sequence, postId, generation)) { return CommentSubmitOutcome.FAILED; }
      this.lastCommentResult = result;
      if (result.success && result.data) {
        this.comments = [result.data].concat(this.comments);
        this.commentsState = LoadState.READY;
        return CommentSubmitOutcome.SENT;
      }
      this.errorMessage = result.message;
      return result.failureKind === ApiFailureKind.NETWORK || result.failureKind === ApiFailureKind.RESULT_UNKNOWN
        ? CommentSubmitOutcome.RESULT_UNKNOWN : CommentSubmitOutcome.FAILED;
    } finally {
      this.interactions.endComment(interaction);
      if (succeeded && this.interactions.current(interaction)) { this.interactions.refresh(target, this.repository); }
      if (sequence === this.sequence) { this.mutating = false; }
    }
  }

  private mergeComments(current: WeiboComment[], incoming: WeiboComment[]): WeiboComment[] {
    return ListMerge.appendUnique<WeiboComment>(current, incoming,
      (comment: WeiboComment): string => comment.id);
  }
}
