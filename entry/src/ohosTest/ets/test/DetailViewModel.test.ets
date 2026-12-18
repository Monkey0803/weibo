import { describe, it, expect } from '@ohos/hypium';
import {
  ApiFailureKind,
  CommentPageResult,
  CommentLoadMode,
  PageResult,
  WeiboComment,
  LoadState,
  Result,
  WeiboLiveState,
  WeiboMediaKind,
  WeiboPost
} from '../../../main/ets/model/WeiboModels';
import {
  DetailRepository,
  DetailViewModel,
  commentsStateAfterExhaustion,
  isCommentPageExhausted,
  mergePostDetail,
  prepareDetailFallback
} from '../../../main/ets/viewmodel/DetailViewModel';

import { TestResultQueue, TestPendingResult } from './TestResultQueue';
import { PostInteractionStore } from '../../../main/ets/service/PostInteractionStore';
import { WeiboSession } from '../../../main/ets/service/WeiboSession';
import { FailurePresentation } from '../../../main/ets/service/FailurePresentation';

class DetailCommentsTestRepository implements DetailRepository {
  readonly cursors: string[] = [];
  readonly pages: TestResultQueue<CommentPageResult> = new TestResultQueue<CommentPageResult>();
  async postDetail(id: string): Promise<Result<WeiboPost>> {
    const post: WeiboPost = new WeiboPost(); post.id = id;
    return Result.ok<WeiboPost>(post);
  }
  comments(_id: string, _mid: string, cursor: string): Promise<Result<CommentPageResult>> {
    this.cursors.push(cursor); return this.pages.next();
  }
  async createCommentDetail(_id: string, _text: string): Promise<Result<WeiboComment>> {
    return Result.fail<WeiboComment>('unused');
  }
}
function commentsTestModel(repository: DetailCommentsTestRepository): DetailViewModel {
  const model: DetailViewModel = new DetailViewModel(repository, new PostInteractionStore());
  model.post.id = 'comment-post';
  return model;
}
function emptyCommentsPage(): Result<CommentPageResult> {
  return Result.ok<CommentPageResult>(new CommentPageResult(new PageResult<WeiboComment>([]), CommentLoadMode.HOT));
}
function expectMessageResource(message: ResourceStr, expected: Resource): void {
  expect(typeof message === 'string').assertFalse();
  if (typeof message !== 'string') { expect(message.id).assertEqual(expected.id); }
}

export default function detailViewModelTest() {
  describe('DetailViewModel', () => {
    it('comment_pagination_keeps_typed_failure_and_retries_same_cursor', 0, async (): Promise<void> => {
      const repository: DetailCommentsTestRepository = new DetailCommentsTestRepository();
      const model: DetailViewModel = commentsTestModel(repository);
      const comment: WeiboComment = new WeiboComment(); comment.id = 'c';
      repository.pages.enqueue(Result.ok<CommentPageResult>(new CommentPageResult(
        new PageResult<WeiboComment>([comment], 'hot:flow:1:next', true), CommentLoadMode.HOT)));
      await model.loadComments();
      const failure = Result.fail<CommentPageResult>('', true, ApiFailureKind.AUTH_EXPIRED, 200);
      repository.pages.enqueue(failure); await model.loadMoreComments();
      expect(model.loadMoreCommentsFailure?.failureKind).assertEqual(ApiFailureKind.AUTH_EXPIRED);
      expect(model.comments.length).assertEqual(1);
      expect(model.commentsState).assertEqual(LoadState.READY);
      repository.pages.enqueue(emptyCommentsPage()); await model.loadMoreComments();
      expect(model.loadMoreCommentsFailure).assertUndefined();
      expect(repository.cursors[1]).assertEqual('hot:flow:1:next');
      expect(repository.cursors[1]).assertEqual(repository.cursors[2]);
      expect(model.loadMoreCommentsFailed).assertFalse();
    });
    it('comment_pagination_preserves_cooldown_and_drops_late_failure', 0, async (): Promise<void> => {
      const repository: DetailCommentsTestRepository = new DetailCommentsTestRepository();
      const model: DetailViewModel = commentsTestModel(repository);
      const comment: WeiboComment = new WeiboComment(); comment.id = 'c';
      repository.pages.enqueue(Result.ok<CommentPageResult>(new CommentPageResult(
        new PageResult<WeiboComment>([comment], 'hot:next', true), CommentLoadMode.HOT)));
      await model.loadComments();
      repository.pages.enqueue(Result.fail<CommentPageResult>('', false, ApiFailureKind.RATE_LIMITED, 429, '', 12000));
      await model.loadMoreComments();
      expect(model.loadMoreCommentsFailure?.retryAfterMs).assertEqual(12000);
      expectMessageResource(FailurePresentation.message(model.loadMoreCommentsFailure ?? Result.fail<CommentPageResult>('')),
        $r('app.string.error_rate_limited_wait', 12));
      const pending: TestPendingResult<CommentPageResult> = repository.pages.defer();
      const loading: Promise<void> = model.loadMoreComments();
      model.invalidate(); pending.finish(Result.fail<CommentPageResult>('', true, ApiFailureKind.AUTH_EXPIRED));
      await loading;
      expect(model.loadMoreCommentsFailure).assertUndefined();
      expect(model.comments[0].id).assertEqual('c');
    });
    it('first_comment_failure_keeps_all_login_expiry_signals', 0, async (): Promise<void> => {
      const failures: Result<CommentPageResult>[] = [
        Result.fail<CommentPageResult>('misleading API message', true, ApiFailureKind.API_REJECTED),
        Result.fail<CommentPageResult>('暂无数据', false, ApiFailureKind.AUTH_EXPIRED),
        Result.fail<CommentPageResult>('', false, ApiFailureKind.NO_COOKIE)
      ];
      for (const failure of failures) {
        const repository: DetailCommentsTestRepository = new DetailCommentsTestRepository();
        const model: DetailViewModel = commentsTestModel(repository);
        repository.pages.enqueue(failure);
        await model.loadComments();
        expect(model.commentsState).assertEqual(LoadState.ERROR);
        expect(model.commentsFailure?.failureKind).assertEqual(failure.failureKind);
        expect(model.commentsFailure?.authRequired).assertEqual(failure.authRequired);
        expect(model.commentsFailure?.message).assertEqual(failure.message);
        expect(FailurePresentation.requiresLogin(failure)).assertTrue();
        expectMessageResource(FailurePresentation.message(failure), $r('app.string.error_login_expired'));
      }
    });
    it('ordinary_comment_failure_keeps_reason_and_retry_instead_of_login', 0, async (): Promise<void> => {
      const repository: DetailCommentsTestRepository = new DetailCommentsTestRepository();
      const model: DetailViewModel = commentsTestModel(repository);
      const failure: Result<CommentPageResult> = Result.fail<CommentPageResult>('offline detail', false, ApiFailureKind.NETWORK);
      repository.pages.enqueue(failure); await model.loadComments();
      expect(model.commentsState).assertEqual(LoadState.ERROR);
      expect(model.commentsFailure?.failureKind).assertEqual(ApiFailureKind.NETWORK);
      expect(FailurePresentation.requiresLogin(failure)).assertFalse();
      expectMessageResource(FailurePresentation.message(failure), $r('app.string.failure_network'));
      expectMessageResource(FailurePresentation.message(Result.fail<boolean>('internal', false, ApiFailureKind.PARSE)),
        $r('app.string.failure_parse'));
      expectMessageResource(FailurePresentation.read(ApiFailureKind.HTTP_STATUS, $r('app.string.pagination_load_failed')),
        $r('app.string.pagination_load_failed'));
      expectMessageResource(FailurePresentation.message(Result.fail<boolean>('', false, ApiFailureKind.NETWORK)),
        $r('app.string.failure_network'));
      expect(FailurePresentation.requiresLogin(Result.fail<boolean>('', false, ApiFailureKind.RATE_LIMITED))).assertFalse();
      expectMessageResource(FailurePresentation.message(Result.fail<boolean>('opaque', false, ApiFailureKind.RATE_LIMITED)),
        $r('app.string.error_rate_limited'));
    });
    it('comment_retry_clears_failure_while_loading_and_after_empty_success', 0, async (): Promise<void> => {
      const repository: DetailCommentsTestRepository = new DetailCommentsTestRepository();
      const model: DetailViewModel = commentsTestModel(repository);
      repository.pages.enqueue(Result.fail<CommentPageResult>('expired', true, ApiFailureKind.AUTH_EXPIRED));
      await model.loadComments();
      const pending: TestPendingResult<CommentPageResult> = repository.pages.defer();
      const retry: Promise<void> = model.loadComments();
      expect(model.commentsState).assertEqual(LoadState.LOADING);
      expect(model.commentsFailure).assertUndefined();
      pending.finish(emptyCommentsPage()); await retry;
      expect(model.commentsState).assertEqual(LoadState.EMPTY);
      expect(model.commentsFailure).assertUndefined();
    });
    it('old_comment_auth_error_cannot_replace_newer_refresh_success', 0, async (): Promise<void> => {
      const repository: DetailCommentsTestRepository = new DetailCommentsTestRepository();
      const model: DetailViewModel = commentsTestModel(repository);
      const pending: TestPendingResult<CommentPageResult> = repository.pages.defer();
      const old: Promise<void> = model.loadComments();
      repository.pages.enqueue(emptyCommentsPage()); await model.loadComments();
      pending.finish(Result.fail<CommentPageResult>('expired', true, ApiFailureKind.AUTH_EXPIRED)); await old;
      expect(model.commentsState).assertEqual(LoadState.EMPTY);
      expect(model.commentsFailure).assertUndefined();
    });
    it('loading_another_post_clears_previous_comment_failure', 0, async (): Promise<void> => {
      const repository: DetailCommentsTestRepository = new DetailCommentsTestRepository();
      const model: DetailViewModel = commentsTestModel(repository);
      repository.pages.enqueue(Result.fail<CommentPageResult>('expired', true)); await model.loadComments();
      const post: WeiboPost = new WeiboPost(); post.id = 'next-post';
      repository.pages.enqueue(emptyCommentsPage()); await model.load(post);
      expect(model.post.id).assertEqual('next-post');
      expect(model.commentsState).assertEqual(LoadState.EMPTY);
      expect(model.commentsFailure).assertUndefined();
    });
    it('account_change_discards_late_comment_auth_failure', 0, async (): Promise<void> => {
      const repository: DetailCommentsTestRepository = new DetailCommentsTestRepository();
      const model: DetailViewModel = commentsTestModel(repository);
      const pending: TestPendingResult<CommentPageResult> = repository.pages.defer();
      const old: Promise<void> = model.loadComments();
      WeiboSession.invalidateRequests();
      pending.finish(Result.fail<CommentPageResult>('expired', true)); await old;
      expect(model.commentsFailure).assertUndefined();
    });
    it('leaving_detail_clears_failure_and_discards_late_comment_errors', 0, async (): Promise<void> => {
      const repository: DetailCommentsTestRepository = new DetailCommentsTestRepository();
      const model: DetailViewModel = commentsTestModel(repository);
      repository.pages.enqueue(Result.fail<CommentPageResult>('expired', true)); await model.loadComments();
      model.invalidate(); expect(model.commentsFailure).assertUndefined();
      const pending: TestPendingResult<CommentPageResult> = repository.pages.defer();
      const old: Promise<void> = model.loadComments(); model.invalidate();
      pending.finish(Result.fail<CommentPageResult>('expired', true)); await old;
      expect(model.commentsFailure).assertUndefined();
    });
    it('keeps_live_semantics_when_detail_only_contains_stream_video', 0, () => {
      const initial: WeiboPost = new WeiboPost();
      initial.media.kind = WeiboMediaKind.LIVE;
      initial.media.pageUrl = 'https://weibo.com/l/wblive/p/show/123';
      initial.media.pageTitle = '发布会直播';
      initial.media.liveState = WeiboLiveState.ACTIVE;

      const detail: WeiboPost = new WeiboPost();
      detail.media.kind = WeiboMediaKind.VIDEO;
      detail.media.videoUrl = 'https://example.com/live.m3u8';

      const merged: WeiboPost = mergePostDetail(detail, initial);
      expect(merged.media.kind).assertEqual(WeiboMediaKind.LIVE);
      expect(merged.media.pageUrl).assertEqual(initial.media.pageUrl);
      expect(merged.media.pageTitle).assertEqual(initial.media.pageTitle);
      expect(merged.media.liveState).assertEqual(WeiboLiveState.ACTIVE);
    });

    it('marks_long_initial_post_when_detail_request_fails', 0, () => {
      const initial: WeiboPost = new WeiboPost();
      initial.isLongText = true;
      const fallback: WeiboPost = prepareDetailFallback(initial);
      expect(fallback.fullTextUnavailable).assertTrue();

      const shortPost: WeiboPost = new WeiboPost();
      expect(prepareDetailFallback(shortPost).fullTextUnavailable).assertFalse();
    });

    it('clears_stale_full_text_error_after_detail_succeeds', 0, () => {
      const initial: WeiboPost = new WeiboPost();
      initial.fullTextUnavailable = true;
      const detail: WeiboPost = new WeiboPost();
      detail.text = 'Full text';
      expect(mergePostDetail(detail, initial).fullTextUnavailable).assertFalse();
    });

    it('treats_no_data_from_comment_pagination_as_normal_completion', 0, () => {
      const noData: Result<CommentPageResult> = Result.fail<CommentPageResult>(
        '暂无数据', false, ApiFailureKind.API_REJECTED);
      expect(isCommentPageExhausted(noData)).assertTrue();
      expect(commentsStateAfterExhaustion(1)).assertEqual(LoadState.READY);
      expect(commentsStateAfterExhaustion(0)).assertEqual(LoadState.EMPTY);
    });

    it('keeps_real_comment_failures_visible', 0, () => {
      const network: Result<CommentPageResult> = Result.fail<CommentPageResult>(
        '暂无数据', false, ApiFailureKind.NETWORK);
      const rejected: Result<CommentPageResult> = Result.fail<CommentPageResult>(
        '请求过于频繁', false, ApiFailureKind.API_REJECTED);
      const permission: Result<CommentPageResult> = Result.fail<CommentPageResult>(
        '没有数据访问权限', false, ApiFailureKind.API_REJECTED);
      const forbidden: Result<CommentPageResult> = Result.fail<CommentPageResult>(
        '暂无数据', true, ApiFailureKind.API_REJECTED, 403);
      expect(isCommentPageExhausted(network)).assertFalse();
      expect(isCommentPageExhausted(rejected)).assertFalse();
      expect(isCommentPageExhausted(permission)).assertFalse();
      expect(isCommentPageExhausted(forbidden)).assertFalse();
    });
  });
}
