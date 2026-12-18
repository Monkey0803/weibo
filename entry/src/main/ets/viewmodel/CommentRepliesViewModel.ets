import { FailurePresentation } from '../service/FailurePresentation';
import { CursorHistory } from '../service/CursorHistory';
import { ApiFailureKind, LoadState, PageResult, Result, WeiboComment } from '../model/WeiboModels';
import { ListMerge } from '../service/ListMerge';
import { WeiboSession } from '../service/WeiboSession';
import { weiboRepository } from '../service/WeiboRepository';

export interface CommentRepliesRepository {
  commentReplies(postId: string, commentId: string, cursor: string): Promise<Result<PageResult<WeiboComment>>>;
}

/** 一次弹层拥有一份回复列表；关闭即释放，不修改主评论的预览。 */
@ObservedV2
export class CommentRepliesViewModel {
  @Trace comment: WeiboComment = new WeiboComment();
  @Trace items: WeiboComment[] = [];
  @Trace state: LoadState = LoadState.IDLE;
  @Trace loadingMore: boolean = false;
  @Trace hasMore: boolean = false;
  @Trace loadMoreFailed: boolean = false;
  @Trace paginationStalled: boolean = false;
  @Trace manualMoreRequired: boolean = false;
  @Trace failureKind: ApiFailureKind = ApiFailureKind.NONE;
  @Trace errorMessage: string = '';
  @Trace authRequired: boolean = false;
  private postId: string = '';
  private cursor: string = '';
  private sequence: number = 0;
  private generation: number = 0;
  private readonly seenCursors: CursorHistory = new CursorHistory();
  private readonly repository: CommentRepliesRepository;
  private readonly sessionGeneration: () => number;

  constructor(repository: CommentRepliesRepository = weiboRepository,
    sessionGeneration: () => number = (): number => WeiboSession.generation()) {
    this.repository = repository;
    this.sessionGeneration = sessionGeneration;
  }

  async open(postId: string, comment: WeiboComment): Promise<void> {
    this.close();
    this.postId = postId;
    this.comment = comment;
    this.generation = this.sessionGeneration();
    await this.reload();
  }

  close(): void {
    this.sequence++;
    this.postId = '';
    this.comment = new WeiboComment();
    this.items = [];
    this.cursor = '';
    this.state = LoadState.IDLE;
    this.loadingMore = false;
    this.hasMore = false;
    this.loadMoreFailed = false;
    this.paginationStalled = false;
    this.manualMoreRequired = false;
    this.errorMessage = '';
    this.authRequired = false;
    this.seenCursors.reset();
  }

  /** 关闭动画开始即使请求失效，内容保留到 onDisappear。 */
  invalidate(): void {
    this.sequence++;
    this.hasMore = false;
    this.loadingMore = false;
    this.postId = '';
  }

  async reload(): Promise<void> {
    if (this.postId.length === 0 || this.state === LoadState.LOADING || this.authRequired) { return; }
    // Keep previously read replies while rebuilding the cursor chain.
    this.cursor = '';
    this.hasMore = false;
    this.loadMoreFailed = false;
    this.paginationStalled = false;
    this.manualMoreRequired = false;
    this.errorMessage = '';
    this.seenCursors.reset();
    await this.request(false);
  }

  async loadMore(): Promise<void> {
    if (this.loadingMore || !this.hasMore || (this.state !== LoadState.READY && this.state !== LoadState.EMPTY) ||
      this.authRequired || this.paginationStalled || this.manualMoreRequired) { return; }
    await this.request(true);
  }

  async continueLoading(): Promise<void> {
    if (!this.manualMoreRequired) { return; }
    this.manualMoreRequired = false;
    await this.loadMore();
  }

  private async request(more: boolean): Promise<void> {
    if (this.generation !== this.sessionGeneration()) { this.close(); return; }
    const sequence: number = ++this.sequence;
    const requestedCursor: string = more ? this.cursor : '';
    this.errorMessage = '';
    this.loadMoreFailed = false;
    if (more) { this.loadingMore = true; } else { this.state = LoadState.LOADING; }
    let result: Result<PageResult<WeiboComment>>;
    try {
      result = await this.repository.commentReplies(this.postId, this.comment.id, requestedCursor);
    } catch (_) {
      result = Result.fail<PageResult<WeiboComment>>('', false, ApiFailureKind.NETWORK);
    }
    if (sequence !== this.sequence) { return; }
    if (this.generation !== this.sessionGeneration()) { this.close(); return; }
    this.loadingMore = false;
    if (!result.success || result.data === undefined) {
      this.errorMessage = result.message;
      this.failureKind = FailurePresentation.kind(result);
      this.authRequired = FailurePresentation.requiresLogin(result);
      if (more) { this.loadMoreFailed = true; } else { this.state = LoadState.ERROR; }
      return;
    }
    const page: PageResult<WeiboComment> = result.data;
    const merged: WeiboComment[] = ListMerge.appendUnique<WeiboComment>(this.items, page.items,
      (item: WeiboComment): string => item.id);
    // 游标循环无法推进；有效游标但没有新增内容时，交由用户手动继续，避免无限预取。
    this.paginationStalled = page.hasMore && !this.seenCursors.advance(page.nextCursor);
    this.manualMoreRequired = page.hasMore && !this.paginationStalled && merged.length === this.items.length;
    this.items = merged;
    this.cursor = page.nextCursor;
    this.hasMore = page.hasMore && !this.paginationStalled;
    this.state = this.items.length > 0 ? LoadState.READY : LoadState.EMPTY;
  }
}
