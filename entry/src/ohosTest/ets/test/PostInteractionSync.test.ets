import { describe, it, expect } from '@ohos/hypium';
import { ApiFailureKind, FeedKind, SearchKind, CommentPageResult, CommentLoadMode, PageResult, PostInteractionState, Result, WeiboComment, WeiboPost } from '../../../main/ets/model/WeiboModels';
import { PostInteractionStore, PostInteractionRead } from '../../../main/ets/service/PostInteractionStore';
import { WeiboRepository } from '../../../main/ets/service/WeiboRepository';
import { WeiboParser } from '../../../main/ets/service/WeiboParser';
import { WeiboSession } from '../../../main/ets/service/WeiboSession';
import { WeiboHttpClient } from '../../../main/ets/service/WeiboHttpClient';
import { accountManager } from '../../../main/ets/service/AccountManager';
import { WeiboWriteOperation, WriteVerificationSnapshot, WriteOperationGuard } from '../../../main/ets/service/WriteOperationGuard';
import { RateLimitPolicy } from '../../../main/ets/service/RateLimitPolicy';
import { PostInteractionViewModel } from '../../../main/ets/viewmodel/PostInteractionViewModel';
import { CommentSubmitOutcome, DetailViewModel, DetailRepository } from '../../../main/ets/viewmodel/DetailViewModel';

class InteractionSyncDeferred<T> {
  readonly promise: Promise<T>;
  private finish: (result: T) => void = (_result: T): void => {};
  constructor() { this.promise = new Promise<T>((resolve): void => { this.finish = resolve; }); }
  resolve(result: T): void { this.finish(result); }
}

class InteractionSyncRepository extends WeiboRepository implements DetailRepository {
  readonly directions: boolean[] = [];
  readonly reads: InteractionSyncDeferred<Result<WeiboPost>>[] = [];
  writeResult: Result<boolean> = Result.ok<boolean>(true);
  likeWait: InteractionSyncDeferred<Result<boolean>> | undefined = undefined;
  commentWait: InteractionSyncDeferred<Result<WeiboComment>> | undefined = undefined;
  async like(_id: string, liked: boolean): Promise<Result<boolean>> {
    this.directions.push(liked);
    return this.likeWait !== undefined ? await this.likeWait.promise : this.writeResult;
  }
  async repost(_id: string, _mid: string, _text: string): Promise<Result<boolean>> { return this.writeResult; }
  async favorite(_id: string, _liked: boolean): Promise<Result<boolean>> { return this.writeResult; }
  async postDetail(_id: string): Promise<Result<WeiboPost>> {
    const read: InteractionSyncDeferred<Result<WeiboPost>> = new InteractionSyncDeferred<Result<WeiboPost>>();
    this.reads.push(read);
    return await read.promise;
  }
  async comments(_id: string, _mid: string, _cursor: string): Promise<Result<CommentPageResult>> {
    return Result.ok<CommentPageResult>(new CommentPageResult(new PageResult<WeiboComment>([], '', false), CommentLoadMode.HOT));
  }
  async createCommentDetail(_id: string, _text: string): Promise<Result<WeiboComment>> {
    const comment: WeiboComment = new WeiboComment(); comment.id = 'new-comment';
    return this.commentWait !== undefined ? await this.commentWait.promise : Result.ok<WeiboComment>(comment);
  }
}

class InteractionSyncHttpClient extends WeiboHttpClient {
  calls: number = 0;
  body: string = '';
  response: InteractionSyncDeferred<Result<string>> | undefined = undefined;
  async get(_url: string, _referer: string = ''): Promise<Result<string>> {
    this.calls++;
    return this.response !== undefined ? await this.response.promise : Result.ok<string>(this.body);
  }
}

function interactionSyncPost(id: string = 'shared'): WeiboPost {
  const post: WeiboPost = new WeiboPost(); post.id = id; post.likesCount = 3; post.commentsCount = 4; post.repostsCount = 5;
  return post;
}
async function interactionSyncFlush(): Promise<void> {
  await new Promise<void>((resolve): void => { setTimeout(resolve, 0); });
}

export default function postInteractionSyncTest(): void {
  describe('PostInteractionSync', (): void => {
    it('reuses_visible_state_across_eviction_and_invalidates_it_after_clear', 0, (): void => {
      const store = new PostInteractionStore(2);
      const a = interactionSyncPost('a');
      const b = interactionSyncPost('b');
      const first = store.stateFor(a);
      const second = store.stateFor(b);
      if (!first || !second) { expect(false).assertTrue(); return; }
      for (let index = 0; index < 100; index++) {
        expect(store.stateFor(a) === first).assertTrue();
      }
      store.stateFor(interactionSyncPost('c'));
      second.pending = true;
      expect(store.pending('b')).assertFalse();
      expect(store.current(second)).assertTrue();
      expect(store.stateFor(interactionSyncPost('b')) === second).assertTrue();
      expect(store.pending('b')).assertTrue();
      store.clear();
      expect(store.current(second)).assertFalse();
      expect(store.stateFor(b) === second).assertFalse();
    });

    it('never_evicts_pending_writes_or_comments_to_admit_another_card', 0, (): void => {
      const store = new PostInteractionStore(2);
      const first = store.stateFor(interactionSyncPost('one'));
      const second = store.stateFor(interactionSyncPost('two'));
      if (!first || !second) { expect(false).assertTrue(); return; }
      first.pending = true;
      second.pendingComments = 1;
      expect(store.stateFor(interactionSyncPost('three')) === undefined).assertTrue();
      second.pendingComments = 0;
      expect(store.stateFor(interactionSyncPost('three')) !== undefined).assertTrue();
      expect(store.pending('one')).assertTrue();
    });
    it('success_updates_aliases_immediately_then_calibrates_all_counts', 0, async (): Promise<void> => {
      const repository: InteractionSyncRepository = new InteractionSyncRepository();
      const model: PostInteractionViewModel = new PostInteractionViewModel(repository);
      const original: WeiboPost = interactionSyncPost(); const alias: WeiboPost = interactionSyncPost();
      model.remember(original); model.remember(alias);
      expect((await model.toggleLike(original)).success).assertTrue();
      expect(model.liked(alias)).assertTrue(); expect(model.likesCount(alias)).assertEqual(4);
      const remote: WeiboPost = interactionSyncPost(); remote.liked = true; remote.likesCount = 8; remote.commentsCount = 9;
      repository.reads[0].resolve(Result.ok<WeiboPost>(remote)); await interactionSyncFlush();
      expect(model.likesCount(alias)).assertEqual(8); expect(model.commentsCount(alias)).assertEqual(9);
      expect(original.likesCount).assertEqual(8);
    });
    it('stale_server_like_flag_cannot_reverse_a_confirmed_write_or_repeat_its_direction', 0, async (): Promise<void> => {
      const store: PostInteractionStore = new PostInteractionStore();
      const repository: InteractionSyncRepository = new InteractionSyncRepository();
      const model: PostInteractionViewModel = new PostInteractionViewModel(repository, 512, store);
      const post: WeiboPost = interactionSyncPost();
      await model.toggleLike(post);
      repository.reads[0].resolve(Result.ok<WeiboPost>(interactionSyncPost())); await interactionSyncFlush();
      expect(model.liked(post)).assertTrue(); expect(model.likesCount(post)).assertEqual(4);
      await model.toggleLike(post);
      expect(repository.directions[1]).assertTrue();
      const stale: WeiboPost = interactionSyncPost(); stale.liked = true;
      repository.reads[1].resolve(Result.ok<WeiboPost>(stale)); await interactionSyncFlush();
      expect(model.liked(post)).assertFalse();
      const converged: WeiboPost = interactionSyncPost(); store.accept(converged, store.beginRead());
      expect(model.liked(post)).assertFalse();
    });
    it('unknown_unlike_verification_reads_server_truth_even_with_a_confirmed_local_like', 0, async (): Promise<void> => {
      const client: InteractionSyncHttpClient = new InteractionSyncHttpClient();
      const store: PostInteractionStore = new PostInteractionStore();
      const guard: WriteOperationGuard = new WriteOperationGuard();
      const repository: WeiboRepository = new WeiboRepository(client, guard, store);
      const writer: InteractionSyncRepository = new InteractionSyncRepository();
      const model: PostInteractionViewModel = new PostInteractionViewModel(writer, 512, store);
      const post: WeiboPost = interactionSyncPost('123'); await model.toggleLike(post);
      writer.reads[0].resolve(Result.fail<WeiboPost>('')); await interactionSyncFlush();
      const operation: WeiboWriteOperation = new WeiboWriteOperation(accountManager.activeUserId, 'like', '123', 'true');
      const unknown: Result<boolean> = await guard.run<boolean>(operation,
        async (): Promise<Result<boolean>> => Result.fail<boolean>('', false, ApiFailureKind.NETWORK));
      client.body = '{"idstr":"123","text":"server","liked":false,"attitudes_count":3}';
      const verified: Result<WriteVerificationSnapshot> = await repository.verifyWrite(unknown.writeKey);
      expect(verified.success).assertTrue(); expect(verified.data?.liked).assertFalse();
      expect(model.liked(post)).assertTrue();
      client.body = '{"idstr":"123","text":"incomplete snapshot"}';
      const incomplete: Result<WriteVerificationSnapshot> = await repository.verifyWrite(unknown.writeKey);
      expect(incomplete.success).assertFalse(); expect(incomplete.failureKind).assertEqual(ApiFailureKind.PARSE);
      client.body = '{"idstr":"123","text":"flag only","liked":false}';
      const flagOnly: Result<WriteVerificationSnapshot> = await repository.verifyWrite(unknown.writeKey);
      expect(flagOnly.success).assertTrue(); expect(flagOnly.data?.likesCount).assertUndefined();
    });
    it('second_click_after_five_seconds_sends_destroy_and_never_repeats_create', 0, async (): Promise<void> => {
      const repository: InteractionSyncRepository = new InteractionSyncRepository();
      const model: PostInteractionViewModel = new PostInteractionViewModel(repository);
      const post: WeiboPost = interactionSyncPost();
      await model.toggleLike(post);
      repository.reads[0].resolve(Result.fail<WeiboPost>('', false, ApiFailureKind.NETWORK));
      await new Promise<void>((resolve): void => { setTimeout(resolve, 5000); });
      await model.toggleLike(interactionSyncPost());
      expect(repository.directions.length).assertEqual(2);
      expect(repository.directions[0]).assertFalse(); expect(repository.directions[1]).assertTrue();
      expect(model.liked(post)).assertFalse(); expect(model.likesCount(post)).assertEqual(3);
      repository.reads[1].resolve(Result.fail<WeiboPost>('')); await interactionSyncFlush();
    });
    it('parallel_clicks_issue_one_write_and_failures_never_increment', 0, async (): Promise<void> => {
      const repository: InteractionSyncRepository = new InteractionSyncRepository();
      repository.likeWait = new InteractionSyncDeferred<Result<boolean>>();
      const model: PostInteractionViewModel = new PostInteractionViewModel(repository);
      const post: WeiboPost = interactionSyncPost(); const first: Promise<Result<boolean>> = model.toggleLike(post);
      expect((await model.toggleLike(interactionSyncPost())).success).assertFalse();
      expect(repository.directions.length).assertEqual(1);
      repository.likeWait.resolve(Result.fail<boolean>('', false, ApiFailureKind.RATE_LIMITED, 429, '', 60000));
      expect((await first).failureKind).assertEqual(ApiFailureKind.RATE_LIMITED);
      expect(model.likesCount(post)).assertEqual(3); expect(model.liked(post)).assertFalse();
      expect(repository.reads.length).assertEqual(0);
    });
    it('old_calibration_cannot_overwrite_new_write_and_reads_are_coalesced', 0, async (): Promise<void> => {
      const repository: InteractionSyncRepository = new InteractionSyncRepository();
      const model: PostInteractionViewModel = new PostInteractionViewModel(repository);
      const post: WeiboPost = interactionSyncPost();
      await model.toggleLike(post); await model.toggleLike(post); await model.repostResult(post, 'text');
      expect(repository.reads.length).assertEqual(1);
      const old: WeiboPost = interactionSyncPost(); old.liked = true; old.likesCount = 100;
      repository.reads[0].resolve(Result.ok<WeiboPost>(old)); await interactionSyncFlush();
      expect(model.liked(post)).assertFalse(); expect(model.likesCount(post)).assertEqual(3);
      expect(model.repostsCount(post)).assertEqual(6); expect(repository.reads.length).assertEqual(2);
      repository.reads[1].resolve(Result.fail<WeiboPost>('')); await interactionSyncFlush();
    });
    it('missing_fields_preserve_counts_but_explicit_zero_and_false_are_accepted', 0, (): void => {
      const store: PostInteractionStore = new PostInteractionStore();
      const post: WeiboPost = interactionSyncPost('123'); post.liked = true;
      store.stateFor(post);
      const missing: WeiboPost = WeiboParser.parsePost('{"idstr":"123","text":"x"}');
      store.accept(missing, store.beginRead());
      expect(store.stateFor(post)?.likesCount).assertEqual(3); expect(store.stateFor(post)?.liked).assertTrue();
      const zero: WeiboPost = WeiboParser.parsePost('{"idstr":"123","attitudes_count":0,"comments_count":0,"reposts_count":0,"liked":false}');
      store.accept(zero, store.beginRead());
      expect(store.stateFor(post)?.likesCount).assertEqual(0); expect(store.stateFor(post)?.liked).assertFalse();
      expect(store.stateFor(post)?.commentsCount).assertEqual(0);
    });
    it('list_reads_update_nested_originals_and_reject_out_of_order_snapshots', 0, (): void => {
      const store: PostInteractionStore = new PostInteractionStore();
      const post: WeiboPost = interactionSyncPost(); store.stateFor(post);
      const old: PostInteractionRead = store.beginRead(); const newer: PostInteractionRead = store.beginRead();
      const wrapper: WeiboPost = interactionSyncPost('wrapper'); wrapper.repost = interactionSyncPost(); wrapper.repost.commentsCount = 12;
      store.acceptAll([wrapper], newer); store.accept(interactionSyncPost(), old);
      expect(store.stateFor(post)?.commentsCount).assertEqual(12);
      expect(store.stateFor(wrapper)?.commentsCount).assertEqual(4);
    });
    it('read_started_before_a_write_cannot_restore_old_like_state', 0, async (): Promise<void> => {
      const store: PostInteractionStore = new PostInteractionStore();
      const repository: InteractionSyncRepository = new InteractionSyncRepository();
      const model: PostInteractionViewModel = new PostInteractionViewModel(repository, 512, store);
      const post: WeiboPost = interactionSyncPost(); model.remember(post);
      const old: PostInteractionRead = store.beginRead(); await model.toggleLike(post);
      store.accept(interactionSyncPost(), old);
      expect(model.liked(post)).assertTrue(); expect(model.likesCount(post)).assertEqual(4);
      repository.reads[0].resolve(Result.fail<WeiboPost>('')); await interactionSyncFlush();
    });
    it('comment_success_updates_list_detail_header_and_new_comment_without_waiting_for_read', 0, async (): Promise<void> => {
      const store: PostInteractionStore = new PostInteractionStore();
      const repository: InteractionSyncRepository = new InteractionSyncRepository();
      const list: PostInteractionViewModel = new PostInteractionViewModel(repository, 512, store);
      const detail: DetailViewModel = new DetailViewModel(repository, store);
      const original: WeiboPost = interactionSyncPost(); list.remember(original); detail.post = interactionSyncPost();
      expect(await detail.createComment('hello')).assertEqual(CommentSubmitOutcome.SENT);
      expect(list.commentsCount(original)).assertEqual(5); expect(detail.commentsCount()).assertEqual(5);
      expect(detail.comments[0].id).assertEqual('new-comment'); expect(repository.reads.length).assertEqual(1);
      repository.reads[0].resolve(Result.fail<WeiboPost>('')); await interactionSyncFlush();
    });
    it('reads_during_a_pending_comment_do_not_double_count_a_server_visible_comment', 0, async (): Promise<void> => {
      const store: PostInteractionStore = new PostInteractionStore();
      const repository: InteractionSyncRepository = new InteractionSyncRepository();
      repository.commentWait = new InteractionSyncDeferred<Result<WeiboComment>>();
      const detail: DetailViewModel = new DetailViewModel(repository, store); detail.post = interactionSyncPost();
      const pending: Promise<CommentSubmitOutcome> = detail.createComment('hello');
      const remote: WeiboPost = interactionSyncPost(); remote.commentsCount = 5;
      store.accept(remote, store.beginRead()); expect(detail.commentsCount()).assertEqual(4);
      const comment: WeiboComment = new WeiboComment(); comment.id = 'server-visible';
      repository.commentWait.resolve(Result.ok<WeiboComment>(comment));
      expect(await pending).assertEqual(CommentSubmitOutcome.SENT); expect(detail.commentsCount()).assertEqual(5);
      repository.reads[0].resolve(Result.fail<WeiboPost>('')); await interactionSyncFlush();
      expect(detail.commentsCount()).assertEqual(5);
    });
    it('comment_failure_or_unknown_result_preserves_counts', 0, async (): Promise<void> => {
      const store: PostInteractionStore = new PostInteractionStore();
      const repository: InteractionSyncRepository = new InteractionSyncRepository();
      repository.commentWait = new InteractionSyncDeferred<Result<WeiboComment>>();
      const detail: DetailViewModel = new DetailViewModel(repository, store); detail.post = interactionSyncPost();
      const pending: Promise<CommentSubmitOutcome> = detail.createComment('hello');
      repository.commentWait.resolve(Result.fail<WeiboComment>('', false, ApiFailureKind.RESULT_UNKNOWN));
      expect(await pending).assertEqual(CommentSubmitOutcome.RESULT_UNKNOWN);
      expect(detail.commentsCount()).assertEqual(4); expect(detail.comments.length).assertEqual(0);
      expect(repository.reads.length).assertEqual(0);
    });
    it('late_comment_success_after_leaving_updates_shared_count_but_not_new_detail', 0, async (): Promise<void> => {
      const store: PostInteractionStore = new PostInteractionStore();
      const repository: InteractionSyncRepository = new InteractionSyncRepository();
      repository.commentWait = new InteractionSyncDeferred<Result<WeiboComment>>();
      const detail: DetailViewModel = new DetailViewModel(repository, store); const post: WeiboPost = interactionSyncPost(); detail.post = post;
      const pending: Promise<CommentSubmitOutcome> = detail.createComment('hello'); detail.invalidate(); detail.post = interactionSyncPost('other');
      const comment: WeiboComment = new WeiboComment(); comment.id = 'late';
      repository.commentWait.resolve(Result.ok<WeiboComment>(comment)); await pending;
      expect(store.stateFor(post)?.commentsCount).assertEqual(5); expect(detail.commentsCount()).assertEqual(4);
      expect(detail.comments.length).assertEqual(0);
      repository.reads[0].resolve(Result.fail<WeiboPost>('')); await interactionSyncFlush();
    });
    it('clear_and_session_changes_reject_late_calibration', 0, async (): Promise<void> => {
      const store: PostInteractionStore = new PostInteractionStore();
      const repository: InteractionSyncRepository = new InteractionSyncRepository();
      const model: PostInteractionViewModel = new PostInteractionViewModel(repository, 512, store);
      const post: WeiboPost = interactionSyncPost(); await model.toggleLike(post); model.clear();
      const fresh: WeiboPost = interactionSyncPost(); model.remember(fresh);
      const old: WeiboPost = interactionSyncPost(); old.liked = true; old.likesCount = 99;
      repository.reads[0].resolve(Result.ok<WeiboPost>(old)); await interactionSyncFlush();
      expect(model.liked(fresh)).assertFalse(); expect(model.likesCount(fresh)).assertEqual(3);
      const ticket: PostInteractionRead = store.beginRead(); WeiboSession.invalidateRequests();
      store.accept(old, ticket); expect(model.likesCount(interactionSyncPost())).assertEqual(3);
    });
    it('repository_list_entrypoints_refresh_the_shared_state', 0, async (): Promise<void> => {
      const client: InteractionSyncHttpClient = new InteractionSyncHttpClient();
      const store: PostInteractionStore = new PostInteractionStore();
      const repository: WeiboRepository = new WeiboRepository(client, new WriteOperationGuard(), store);
      const post: WeiboPost = interactionSyncPost('123'); store.stateFor(post);
      client.body = '{"data":{"statuses":[{"idstr":"123","comments_count":20,"liked":true}],"max_id_str":"9"}}';
      await repository.feed(FeedKind.HOT, 1, ''); expect(store.stateFor(post)?.commentsCount).assertEqual(20);
      client.body = '{"data":{"statuses":[{"idstr":"123","comments_count":21}]}}';
      await repository.feed(FeedKind.FOLLOWING, 1, ''); expect(store.stateFor(post)?.commentsCount).assertEqual(21);
      client.body = '{"data":{"statuses":[{"idstr":"123","comments_count":22}]}}';
      await repository.search('test', 1, SearchKind.COMPREHENSIVE); expect(store.stateFor(post)?.commentsCount).assertEqual(22);
      client.body = '{"data":{"statuses":[{"idstr":"123","comments_count":23}]}}';
      await repository.userPosts('user', 1); expect(store.stateFor(post)?.commentsCount).assertEqual(23);
      client.body = '{"data":{"statuses":[{"idstr":"123","comments_count":24}]}}';
      await repository.reposts('parent', 1); expect(store.stateFor(post)?.commentsCount).assertEqual(24);
      expect(store.stateFor(post)?.liked).assertTrue();
    });
    it('calibration_detail_read_skips_full_text_and_does_not_issue_extra_requests', 0, async (): Promise<void> => {
      const client: InteractionSyncHttpClient = new InteractionSyncHttpClient();
      const store: PostInteractionStore = new PostInteractionStore();
      const repository: WeiboRepository = new WeiboRepository(client, new WriteOperationGuard(), store);
      client.body = '{"idstr":"123","isLongText":true,"text":"short","comments_count":7}';
      expect((await repository.postDetail('123', false)).success).assertTrue(); expect(client.calls).assertEqual(1);
      expect(store.stateFor(interactionSyncPost('123'))?.commentsCount).assertEqual(7);
    });
    it('repository_read_started_before_mutation_cannot_undo_it', 0, async (): Promise<void> => {
      const client: InteractionSyncHttpClient = new InteractionSyncHttpClient();
      const store: PostInteractionStore = new PostInteractionStore();
      const repository: WeiboRepository = new WeiboRepository(client, new WriteOperationGuard(), store);
      const writer: InteractionSyncRepository = new InteractionSyncRepository();
      const model: PostInteractionViewModel = new PostInteractionViewModel(writer, 512, store);
      const post: WeiboPost = interactionSyncPost('123'); model.remember(post);
      client.response = new InteractionSyncDeferred<Result<string>>();
      const pending: Promise<Result<PageResult<WeiboPost>>> = repository.feed(FeedKind.HOT, 1, '');
      await model.toggleLike(post);
      client.response.resolve(Result.ok<string>('{"data":{"statuses":[{"idstr":"123","liked":false,"attitudes_count":3}]}}'));
      await pending; expect(model.liked(post)).assertTrue(); expect(model.likesCount(post)).assertEqual(4);
      writer.reads[0].resolve(Result.fail<WeiboPost>('')); await interactionSyncFlush();
    });
    it('rate_limit_respects_retry_after_and_local_block_does_not_extend_wait', 0, (): void => {
      const policy: RateLimitPolicy = new RateLimitPolicy();
      expect(policy.observe(200, '操作频繁', '5', 1000)).assertEqual(5000);
      expect(policy.remaining(5999)).assertEqual(1); expect(policy.remaining(6000)).assertEqual(0);
      expect(RateLimitPolicy.isLimited(200, 'success')).assertFalse();
    });
  });
}
