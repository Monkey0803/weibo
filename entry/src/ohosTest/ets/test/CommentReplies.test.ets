import { describe, expect, it } from '@ohos/hypium';
import { ApiFailureKind, LoadState, PageResult, Result, WeiboComment } from '../../../main/ets/model/WeiboModels';
import { CommentReplyCursor } from '../../../main/ets/service/CommentReplyCursor';
import { WeiboParser } from '../../../main/ets/service/WeiboParser';
import { CommentRepliesRepository, CommentRepliesViewModel } from '../../../main/ets/viewmodel/CommentRepliesViewModel';
import { TestPendingResult, TestResultQueue } from './TestResultQueue';

class ReplyTestRepository implements CommentRepliesRepository {
  readonly calls: string[] = [];
  readonly pages: TestResultQueue<PageResult<WeiboComment>> = new TestResultQueue<PageResult<WeiboComment>>();
  async commentReplies(postId: string, commentId: string, cursor: string): Promise<Result<PageResult<WeiboComment>>> {
    this.calls.push(postId + '/' + commentId + '/' + cursor);
    return await this.pages.next();
  }
}

function replyTestComment(id: string): WeiboComment {
  const comment: WeiboComment = new WeiboComment();
  comment.id = id;
  return comment;
}

function replyTestPage(ids: string[], cursor: string = '', more: boolean = false): Result<PageResult<WeiboComment>> {
  return Result.ok<PageResult<WeiboComment>>(new PageResult<WeiboComment>(
    ids.map((id: string): WeiboComment => replyTestComment(id)), cursor, more));
}

export default function commentRepliesTest(): void {
  describe('CommentReplies', (): void => {
    it('parses_direct_child_array_and_preserves_large_ids_and_cursor_type', 0, (): void => {
      const page: PageResult<WeiboComment> = WeiboParser.parseCommentReplies(
        '{"data":[{"id":90071992547409931234,"text":"reply"}],"max_id":90071992547409935555,"max_id_type":1}');
      expect(page.items.length).assertEqual(1);
      expect(page.items[0].id).assertEqual('90071992547409931234');
      const cursor: CommentReplyCursor = new CommentReplyCursor(page.nextCursor);
      expect(cursor.id).assertEqual('90071992547409935555');
      expect(cursor.type).assertEqual('1');
      expect(page.hasMore).assertTrue();
    });
    it('parses_nested_child_arrays_and_zero_cursor_as_end', 0, (): void => {
      const page: PageResult<WeiboComment> = WeiboParser.parseCommentReplies(
        '{"data":{"comments":[{"idstr":"r"}],"max_id_str":"0","max_id_type":1}}');
      expect(page.items[0].id).assertEqual('r');
      expect(page.hasMore).assertFalse();
      expect(page.nextCursor).assertEqual('');
      expect(WeiboParser.parseCommentReplies('{"data":[],"max_id":0}').items.length).assertEqual(0);
      expect(WeiboParser.parseCommentReplies('{"data":{"data":[],"max_id":"7"}}').nextCursor).assertEqual('7');
    });
    it('rejects_missing_reply_structure_and_missing_identities', 0, (): void => {
      let failures: number = 0;
      for (const raw of ['{}', '{"data":{}}', '{"data":[{"text":"missing id"}]}']) {
        try { WeiboParser.parseCommentReplies(raw); } catch (_) { failures++; }
      }
      expect(failures).assertEqual(3);
    });
    it('loads_fifty_replies_independently_of_two_preview_items', 0, async (): Promise<void> => {
      const repository: ReplyTestRepository = new ReplyTestRepository();
      const model: CommentRepliesViewModel = new CommentRepliesViewModel(repository);
      const parent: WeiboComment = replyTestComment('parent');
      parent.replyCount = 50;
      parent.replies = [replyTestComment('preview1'), replyTestComment('preview2')];
      const ids: string[] = [];
      for (let index: number = 0; index < 50; index++) { ids.push('r' + index.toString()); }
      repository.pages.enqueue(replyTestPage(ids.slice(0, 20), 'a', true));
      await model.open('post', parent);
      expect(model.items.length).assertEqual(20);
      repository.pages.enqueue(replyTestPage(ids.slice(19, 40), 'b', true));
      await model.loadMore();
      repository.pages.enqueue(replyTestPage(ids.slice(39)));
      await model.loadMore();
      expect(model.items.length).assertEqual(50);
      expect(model.items[49].id).assertEqual('r49');
      expect(parent.replies.length).assertEqual(2);
      expect(parent.replyCount).assertEqual(50);
      expect(model.hasMore).assertFalse();
    });
    it('keeps_loaded_content_and_retries_the_same_failed_cursor', 0, async (): Promise<void> => {
      const repository: ReplyTestRepository = new ReplyTestRepository();
      const model: CommentRepliesViewModel = new CommentRepliesViewModel(repository);
      repository.pages.enqueue(replyTestPage(['a'], 'next', true));
      await model.open('post', replyTestComment('c'));
      repository.pages.enqueue(Result.fail<PageResult<WeiboComment>>('offline', false, ApiFailureKind.NETWORK));
      await model.loadMore();
      expect(model.loadMoreFailed).assertTrue();
      expect(model.items[0].id).assertEqual('a');
      expect(model.state).assertEqual(LoadState.READY);
      repository.pages.enqueue(replyTestPage(['b']));
      await model.loadMore();
      expect(repository.calls[1]).assertEqual(repository.calls[2]);
      expect(model.items.length).assertEqual(2);
      expect(model.loadMoreFailed).assertFalse();
    });
    it('shows_first_page_failure_and_allows_retry', 0, async (): Promise<void> => {
      const repository: ReplyTestRepository = new ReplyTestRepository();
      const model: CommentRepliesViewModel = new CommentRepliesViewModel(repository);
      repository.pages.enqueue(Result.fail<PageResult<WeiboComment>>('offline'));
      await model.open('post', replyTestComment('c'));
      expect(model.state).assertEqual(LoadState.ERROR);
      repository.pages.enqueue(replyTestPage(['a']));
      await model.reload();
      expect(model.state).assertEqual(LoadState.READY);
    });
    it('does_not_infer_more_pages_from_reported_total', 0, async (): Promise<void> => {
      const repository: ReplyTestRepository = new ReplyTestRepository();
      const model: CommentRepliesViewModel = new CommentRepliesViewModel(repository);
      const parent: WeiboComment = replyTestComment('c'); parent.replyCount = 50;
      repository.pages.enqueue(replyTestPage(['a', 'b']));
      await model.open('post', parent);
      await model.loadMore();
      expect(model.hasMore).assertFalse();
      expect(model.comment.replyCount).assertEqual(50);
      expect(repository.calls.length).assertEqual(1);
    });
    it('stops_repeated_cursor_without_erasing_new_content', 0, async (): Promise<void> => {
      const repository: ReplyTestRepository = new ReplyTestRepository();
      const model: CommentRepliesViewModel = new CommentRepliesViewModel(repository);
      repository.pages.enqueue(replyTestPage(['a'], 'same', true));
      await model.open('post', replyTestComment('c'));
      repository.pages.enqueue(replyTestPage(['b'], 'same', true));
      await model.loadMore(); await model.loadMore();
      expect(model.paginationStalled).assertTrue();
      expect(model.items.length).assertEqual(2);
      expect(repository.calls.length).assertEqual(2);
      repository.pages.enqueue(replyTestPage(['a', 'c'], 'next', true));
      await model.reload();
      expect(model.paginationStalled).assertFalse();
      expect(model.items.length).assertEqual(3);
      expect(model.items[1].id).assertEqual('b');
    });
    it('stops_missing_and_cyclic_cursors', 0, async (): Promise<void> => {
      const repository: ReplyTestRepository = new ReplyTestRepository();
      const model: CommentRepliesViewModel = new CommentRepliesViewModel(repository);
      repository.pages.enqueue(replyTestPage(['a'], 'one', true));
      await model.open('post', replyTestComment('c'));
      repository.pages.enqueue(replyTestPage(['b'], 'two', true));
      await model.loadMore();
      repository.pages.enqueue(replyTestPage(['c'], 'one', true));
      await model.loadMore();
      expect(model.paginationStalled).assertTrue();
      expect(model.items.length).assertEqual(3);
      expect(model.hasMore).assertFalse();
      repository.pages.enqueue(replyTestPage(['a'], '', true));
      await model.open('post', replyTestComment('c'));
      expect(model.paginationStalled).assertTrue();
    });
    it('allows_manual_continue_after_empty_or_duplicate_only_advancing_pages', 0, async (): Promise<void> => {
      for (const duplicate of [true, false]) {
        const repository: ReplyTestRepository = new ReplyTestRepository();
        const model: CommentRepliesViewModel = new CommentRepliesViewModel(repository);
        repository.pages.enqueue(replyTestPage(['a'], 'one', true));
        await model.open('post', replyTestComment('c'));
        repository.pages.enqueue(replyTestPage(duplicate ? ['a'] : [], 'two', true));
        await model.loadMore();
        expect(model.paginationStalled).assertFalse();
        expect(model.hasMore).assertTrue();
        expect(model.manualMoreRequired).assertTrue();
        expect(model.items.length).assertEqual(1);
        await model.loadMore();
        expect(repository.calls.length).assertEqual(2);
        repository.pages.enqueue(replyTestPage(['b']));
        await model.continueLoading();
        expect(repository.calls[2]).assertEqual('post/c/two');
        expect(model.items.length).assertEqual(2);
      }
    });
    it('ignores_late_responses_after_close_and_reopen', 0, async (): Promise<void> => {
      const repository: ReplyTestRepository = new ReplyTestRepository();
      const model: CommentRepliesViewModel = new CommentRepliesViewModel(repository);
      const pending: TestPendingResult<PageResult<WeiboComment>> = repository.pages.defer();
      const old: Promise<void> = model.open('post', replyTestComment('old'));
      model.close();
      repository.pages.enqueue(replyTestPage(['new']));
      await model.open('post', replyTestComment('new'));
      pending.finish(replyTestPage(['old'])); await old;
      expect(model.comment.id).assertEqual('new');
      expect(model.items[0].id).assertEqual('new');
    });
    it('invalidates_at_start_of_close_animation', 0, async (): Promise<void> => {
      const repository: ReplyTestRepository = new ReplyTestRepository();
      const model: CommentRepliesViewModel = new CommentRepliesViewModel(repository);
      repository.pages.enqueue(replyTestPage(['a'], 'next', true));
      await model.open('post', replyTestComment('c'));
      const pending: TestPendingResult<PageResult<WeiboComment>> = repository.pages.defer();
      const loading: Promise<void> = model.loadMore(); model.invalidate();
      pending.finish(replyTestPage(['late'])); await loading;
      expect(model.items.length).assertEqual(1);
      expect(model.items[0].id).assertEqual('a');
    });
    it('clears_old_account_content_when_generation_changes', 0, async (): Promise<void> => {
      const repository: ReplyTestRepository = new ReplyTestRepository();
      let generation: number = 1;
      const model: CommentRepliesViewModel = new CommentRepliesViewModel(repository, (): number => generation);
      repository.pages.enqueue(replyTestPage(['a'], 'next', true));
      await model.open('post', replyTestComment('c'));
      const pending: TestPendingResult<PageResult<WeiboComment>> = repository.pages.defer();
      const loading: Promise<void> = model.loadMore(); generation++;
      pending.finish(replyTestPage(['late'])); await loading;
      expect(model.items.length).assertEqual(0);
      expect(model.state).assertEqual(LoadState.IDLE);
      expect(model.loadingMore).assertFalse();
    });
    it('prevents_concurrent_loads_and_stops_after_auth_expiry', 0, async (): Promise<void> => {
      const repository: ReplyTestRepository = new ReplyTestRepository();
      const model: CommentRepliesViewModel = new CommentRepliesViewModel(repository);
      repository.pages.enqueue(replyTestPage(['a'], 'next', true));
      await model.open('post', replyTestComment('c'));
      const pending: TestPendingResult<PageResult<WeiboComment>> = repository.pages.defer();
      const loading: Promise<void> = model.loadMore(); await model.loadMore();
      expect(repository.calls.length).assertEqual(2);
      pending.finish(Result.fail<PageResult<WeiboComment>>('', true, ApiFailureKind.AUTH_EXPIRED)); await loading;
      await model.loadMore(); await model.reload();
      expect(repository.calls.length).assertEqual(2);
      expect(model.authRequired).assertTrue();
      expect(model.items[0].id).assertEqual('a');
    });
    it('empty_first_page_is_explicit_and_reopen_requests_again', 0, async (): Promise<void> => {
      const repository: ReplyTestRepository = new ReplyTestRepository();
      const model: CommentRepliesViewModel = new CommentRepliesViewModel(repository);
      repository.pages.enqueue(replyTestPage([]));
      await model.open('post', replyTestComment('c'));
      expect(model.state).assertEqual(LoadState.EMPTY);
      model.close(); repository.pages.enqueue(replyTestPage(['fresh']));
      await model.open('post', replyTestComment('c'));
      expect(model.items[0].id).assertEqual('fresh');
      expect(repository.calls.length).assertEqual(2);
    });
  });
}
