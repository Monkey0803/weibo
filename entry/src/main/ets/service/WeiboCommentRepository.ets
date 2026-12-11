import { CommentFlowCursor } from './CommentFlowCursor';
import { accountManager } from './AccountManager';
import { CommentReplyCursor } from './CommentReplyCursor';
import { WeiboWriteOperation } from './WriteOperationGuard';
import { ApiFailureKind, CommentLoadMode, CommentPageResult, PageResult, Result, WeiboComment } from '../model/WeiboModels';
import { WeiboParser } from './WeiboParser';
import { WeiboSession } from './WeiboSession';
import { WeiboRequestPolicy, WeiboWriteRequest } from './WeiboRequestPolicy';
import { WeiboRepositoryContext } from './WeiboRepositoryContext';

export class WeiboCommentRepository {
  private readonly context: WeiboRepositoryContext;
  private static readonly BASIC_COMMENT_CURSOR_PREFIX: string = 'basic:';
  private static readonly HOT_COMMENT_CURSOR_PREFIX: string = 'hot:';

  constructor(context: WeiboRepositoryContext) { this.context = context; }

  async comments(postId: string, mid: string, cursor: string): Promise<Result<CommentPageResult>> {
    const contentId: string = mid.length > 0 ? mid : postId;
    if (cursor.startsWith(WeiboCommentRepository.BASIC_COMMENT_CURSOR_PREFIX)) {
      const pageText: string = cursor.substring(WeiboCommentRepository.BASIC_COMMENT_CURSOR_PREFIX.length);
      const page: number = Number.parseInt(pageText);
      return this.basicComments(contentId, Number.isNaN(page) ? 1 : page);
    }
    const hotCursor: string = cursor.startsWith(WeiboCommentRepository.HOT_COMMENT_CURSOR_PREFIX) ?
      cursor.substring(WeiboCommentRepository.HOT_COMMENT_CURSOR_PREFIX.length) : cursor;
    const hot: Result<CommentPageResult> = await this.hotComments(contentId, hotCursor);
    if (hot.success || cursor.length > 0 || WeiboRepositoryContext.stopsReadFallback<CommentPageResult>(hot)) {
      return hot;
    }
    return this.basicComments(contentId, 1);
  }

  private async hotComments(contentId: string, cursor: string): Promise<Result<CommentPageResult>> {
    const pagination: CommentFlowCursor = new CommentFlowCursor(cursor);
    let url: string = WeiboSession.MOBILE_ORIGIN + '/comments/hotflow?id=' + encodeURIComponent(contentId) +
      '&mid=' + encodeURIComponent(contentId) + '&max_id_type=' + encodeURIComponent(pagination.type);
    if (pagination.id.length > 0) {
      url += '&max_id=' + encodeURIComponent(pagination.id);
    }
    const referer: string = WeiboRequestPolicy.statusReferer(contentId);
    const response: Result<string> = await this.context.client.get(url, referer);
    if (!response.success || !response.data) {
      return Result.fail<CommentPageResult>(response.message, response.authRequired,
        response.failureKind, response.statusCode, '', response.retryAfterMs);
    }
    try {
      const page: PageResult<WeiboComment> = WeiboParser.parseComments(response.data);
      const nextCursor: string = page.hasMore ? WeiboCommentRepository.HOT_COMMENT_CURSOR_PREFIX + page.nextCursor : '';
      const normalized: PageResult<WeiboComment> = new PageResult<WeiboComment>(page.items, nextCursor, page.hasMore);
      return Result.ok<CommentPageResult>(new CommentPageResult(normalized, CommentLoadMode.HOT));
    } catch (error) {
      return this.context.parseFailure<CommentPageResult>('comments.hot', response.data);
    }
  }

  private async basicComments(contentId: string, pageNumber: number): Promise<Result<CommentPageResult>> {
    const url: string = WeiboSession.MOBILE_ORIGIN + '/api/comments/show?id=' + encodeURIComponent(contentId) +
      '&page=' + pageNumber.toString() + '&count=' + WeiboRequestPolicy.PAGE_SIZE.toString();
    const referer: string = WeiboRequestPolicy.statusReferer(contentId);
    const response: Result<string> = await this.context.client.get(url, referer);
    if (!response.success || !response.data) {
      return Result.fail<CommentPageResult>(response.message, response.authRequired,
        response.failureKind, response.statusCode, '', response.retryAfterMs);
    }
    try {
      const page: PageResult<WeiboComment> = WeiboParser.parseBasicComments(response.data, pageNumber);
      const nextCursor: string = page.hasMore ? WeiboCommentRepository.BASIC_COMMENT_CURSOR_PREFIX + page.nextCursor : '';
      const normalized: PageResult<WeiboComment> = new PageResult<WeiboComment>(page.items, nextCursor, page.hasMore);
      return Result.ok<CommentPageResult>(new CommentPageResult(normalized, CommentLoadMode.BASIC));
    } catch (error) {
      return this.context.parseFailure<CommentPageResult>('comments.basic', response.data);
    }
  }


  async createCommentDetail(postId: string, text: string): Promise<Result<WeiboComment>> {
    const operation: WeiboWriteOperation = new WeiboWriteOperation(accountManager.activeUserId, 'comment', postId, text);
    return this.context.write<WeiboComment>(operation,
      (): Promise<Result<WeiboComment>> => this.createCommentDetailCurrent(postId, text));
  }

  private async createCommentDetailCurrent(postId: string, text: string): Promise<Result<WeiboComment>> {
    const request: WeiboWriteRequest = WeiboRequestPolicy.comment(postId, text);
    const response: Result<string> = await this.context.client.post(
      WeiboSession.MOBILE_ORIGIN + request.path, request.body, request.referer);
    if (!response.success || !response.data) {
      return Result.fail<WeiboComment>(response.message, response.authRequired,
        response.success ? ApiFailureKind.PARSE : response.failureKind, response.statusCode, '', response.retryAfterMs);
    }
    try {
      const comment: WeiboComment = WeiboParser.parseCreatedComment(response.data);
      return comment.id.length > 0 ? Result.ok<WeiboComment>(comment) :
        this.context.parseFailure<WeiboComment>('comment.create', response.data);
    } catch (error) {
      return this.context.parseFailure<WeiboComment>('comment.create', response.data);
    }
  }

  async commentReplies(postId: string, commentId: string,
    cursor: string): Promise<Result<PageResult<WeiboComment>>> {
    const pagination: CommentReplyCursor = new CommentReplyCursor(cursor);
    let url: string = WeiboSession.MOBILE_ORIGIN + '/comments/hotFlowChild?cid=' +
      encodeURIComponent(commentId) + '&max_id_type=' + encodeURIComponent(pagination.type);
    if (pagination.id.length > 0) {
      url += '&max_id=' + encodeURIComponent(pagination.id);
    }
    const referer: string = WeiboRequestPolicy.statusReferer(postId) +
      '?cid=' + encodeURIComponent(commentId);
    const response: Result<string> = await this.context.client.get(url, referer);
    if (!response.success || !response.data) {
      return Result.fail<PageResult<WeiboComment>>(response.message, response.authRequired,
        response.failureKind, response.statusCode, '', response.retryAfterMs);
    }
    try {
      return Result.ok<PageResult<WeiboComment>>(WeiboParser.parseCommentReplies(response.data));
    } catch (error) {
      return this.context.parseFailure<PageResult<WeiboComment>>('comments.replies', response.data);
    }
  }
}
