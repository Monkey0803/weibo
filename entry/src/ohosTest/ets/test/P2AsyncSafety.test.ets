import { describe, it, expect } from '@ohos/hypium';
import { ApiFailureKind, CommentLoadMode, CommentPageResult, LoadState, PageResult, Result, WeiboComment, WeiboPost, WeiboUser } from '../../../main/ets/model/WeiboModels';
import { WeiboRepository } from '../../../main/ets/service/WeiboRepository';
import { DetailViewModel, DetailRepository } from '../../../main/ets/viewmodel/DetailViewModel';
import { PostInteractionViewModel, PostInteractionRepository } from '../../../main/ets/viewmodel/PostInteractionViewModel';
import { ProfileViewModel, ProfileRepository } from '../../../main/ets/viewmodel/ProfileViewModel';
import { NotificationPostViewModel, NotificationPostRepository } from '../../../main/ets/viewmodel/NotificationPostViewModel';
import { ListItemKeys } from '../../../main/ets/service/ListItemKeys';
import { DirectMessage } from '../../../main/ets/model/DirectMessageModels';

class P2Deferred<T> {
  readonly promise: Promise<T>;
  private complete: (value: T) => void = (_value: T): void => {};
  constructor() { this.promise = new Promise<T>((resolve): void => { this.complete = resolve; }); }
  finish(value: T): void { this.complete(value); }
}
class P2StateRepository extends WeiboRepository implements DetailRepository, PostInteractionRepository, ProfileRepository, NotificationPostRepository {
  readonly details: Map<string, P2Deferred<Result<WeiboPost>>> = new Map<string, P2Deferred<Result<WeiboPost>>>();
  readonly likes: P2Deferred<Result<boolean>>[] = [];
  readonly follows: P2Deferred<Result<boolean>>[] = [];
  readonly commentPages: P2Deferred<Result<CommentPageResult>>[] = [];
  async deletePost(_id: string, _mid: string): Promise<Result<boolean>> { return Result.ok<boolean>(true); }
  async postDetail(id: string): Promise<Result<WeiboPost>> {
    return await (this.details.get(id)?.promise ?? Promise.resolve<Result<WeiboPost>>(Result.fail<WeiboPost>('missing')));
  }
  async like(_id: string, _liked: boolean): Promise<Result<boolean>> {
    return await (this.likes.shift()?.promise ?? Promise.resolve<Result<boolean>>(Result.fail<boolean>('missing')));
  }
  async follow(_id: string, _following: boolean): Promise<Result<boolean>> {
    return await (this.follows.shift()?.promise ?? Promise.resolve<Result<boolean>>(Result.fail<boolean>('missing')));
  }
  async comments(_id: string, _mid: string, _cursor: string): Promise<Result<CommentPageResult>> {
    return await (this.commentPages.shift()?.promise ?? Promise.resolve<Result<CommentPageResult>>(p2CommentPage([])));
  }
}
function p2Post(id: string): WeiboPost { const post: WeiboPost = new WeiboPost(); post.id = id; return post; }
function p2CommentPage(ids: string[], cursor: string = ''): Result<CommentPageResult> {
  const items: WeiboComment[] = ids.map((id: string): WeiboComment => { const item: WeiboComment = new WeiboComment(); item.id = id; return item; });
  return Result.ok<CommentPageResult>(new CommentPageResult(new PageResult<WeiboComment>(items, cursor, cursor.length > 0), CommentLoadMode.HOT));
}

export default function p2AsyncSafetyTest(): void {
  describe('P2AsyncSafety', (): void => {
    it('old_like_does_not_change_or_unlock_recreated_state_for_the_same_post', 0, async (): Promise<void> => {
      const repository: P2StateRepository = new P2StateRepository();
      const first: P2Deferred<Result<boolean>> = new P2Deferred<Result<boolean>>();
      const second: P2Deferred<Result<boolean>> = new P2Deferred<Result<boolean>>();
      repository.likes.push(first, second);
      const model: PostInteractionViewModel = new PostInteractionViewModel(repository);
      const post: WeiboPost = p2Post('same');
      const old: Promise<Result<boolean>> = model.toggleLike(post);
      model.clear();
      const fresh: Promise<Result<boolean>> = model.toggleLike(post);
      first.finish(Result.ok<boolean>(true));
      expect((await old).success).assertFalse();
      expect(model.liked(post)).assertFalse();
      expect(model.pending(post.id)).assertTrue();
      second.finish(Result.ok<boolean>(true));
      expect((await fresh).success).assertTrue();
      expect(model.liked(post)).assertTrue();
    });
    it('bounded_interaction_cache_retains_pending_states_and_updates_the_source_model', 0, async (): Promise<void> => {
      const repository: P2StateRepository = new P2StateRepository();
      const pending: P2Deferred<Result<boolean>> = new P2Deferred<Result<boolean>>();
      repository.likes.push(pending);
      const model: PostInteractionViewModel = new PostInteractionViewModel(repository, 2);
      const first: WeiboPost = p2Post('first');
      const task: Promise<Result<boolean>> = model.toggleLike(first);
      const second: WeiboPost = p2Post('second');
      const before = model.stateFor(second);
      model.remember(p2Post('third'));
      expect(model.pending('first')).assertTrue();
      expect(model.stateFor(second) === before).assertTrue();
      pending.finish(Result.ok<boolean>(true));
      await task;
      expect(first.liked).assertTrue();
      expect(first.likesCount).assertEqual(1);
    });
    it('evicting_the_cache_does_not_resurrect_a_deleted_source_or_alias', 0, async (): Promise<void> => {
      const model: PostInteractionViewModel = new PostInteractionViewModel(new P2StateRepository(), 2);
      const original: WeiboPost = p2Post('deleted');
      const alias: WeiboPost = p2Post('deleted');
      model.remember(original); model.remember(alias);
      expect((await model.deletePost(original)).success).assertTrue();
      model.remember(p2Post('second')); model.remember(p2Post('third'));
      expect(model.deleted(original)).assertTrue();
      expect(model.deleted(alias)).assertTrue();
    });
    it('a_fresh_duplicate_after_eviction_keeps_the_known_deletion', 0, async (): Promise<void> => {
      const model: PostInteractionViewModel = new PostInteractionViewModel(new P2StateRepository(), 1);
      const original: WeiboPost = p2Post('deleted');
      await model.deletePost(original);
      model.remember(p2Post('other'));
      const previouslyUnregistered: WeiboPost = p2Post('deleted');
      expect(model.deleted(previouslyUnregistered)).assertTrue();
      expect(model.deleted(original)).assertTrue();
    });
    it('an_old_follow_finally_does_not_unlock_a_new_request_on_the_same_user_object', 0, async (): Promise<void> => {
      const repository: P2StateRepository = new P2StateRepository();
      const first: P2Deferred<Result<boolean>> = new P2Deferred<Result<boolean>>();
      const second: P2Deferred<Result<boolean>> = new P2Deferred<Result<boolean>>();
      repository.follows.push(first, second);
      const model: ProfileViewModel = new ProfileViewModel(repository); model.user.id = 'same';
      const old: Promise<Result<boolean>> = model.toggleFollow(); model.invalidate();
      const fresh: Promise<Result<boolean>> = model.toggleFollow();
      first.finish(Result.ok<boolean>(true)); await old;
      expect(model.followPending).assertTrue();
      second.finish(Result.ok<boolean>(true)); await fresh;
      expect(model.followPending).assertFalse();
    });
    it('follow_completion_does_not_mutate_a_different_profile', 0, async (): Promise<void> => {
      const repository: P2StateRepository = new P2StateRepository();
      const pending: P2Deferred<Result<boolean>> = new P2Deferred<Result<boolean>>();
      repository.follows.push(pending);
      const model: ProfileViewModel = new ProfileViewModel(repository);
      model.user.id = 'A';
      const task: Promise<Result<boolean>> = model.toggleFollow();
      model.user = new WeiboUser(); model.user.id = 'B';
      pending.finish(Result.ok<boolean>(true));
      expect((await task).success).assertFalse();
      expect(model.user.following).assertFalse();
    });
    it('late_detail_cannot_overwrite_a_new_post_or_start_its_comments', 0, async (): Promise<void> => {
      const repository: P2StateRepository = new P2StateRepository();
      const a: P2Deferred<Result<WeiboPost>> = new P2Deferred<Result<WeiboPost>>();
      const b: P2Deferred<Result<WeiboPost>> = new P2Deferred<Result<WeiboPost>>();
      repository.details.set('A', a); repository.details.set('B', b);
      const model: DetailViewModel = new DetailViewModel(repository);
      const first: Promise<void> = model.load(p2Post('A'));
      const second: Promise<void> = model.load(p2Post('B'));
      b.finish(Result.ok<WeiboPost>(p2Post('B'))); await second;
      a.finish(Result.ok<WeiboPost>(p2Post('A'))); await first;
      expect(model.post.id).assertEqual('B'); expect(model.state).assertEqual(LoadState.READY);
    });
    it('refresh_discards_an_older_pagination_result', 0, async (): Promise<void> => {
      const repository: P2StateRepository = new P2StateRepository();
      const model: DetailViewModel = new DetailViewModel(repository);
      model.post = p2Post('p');
      const initial: P2Deferred<Result<CommentPageResult>> = new P2Deferred<Result<CommentPageResult>>();
      repository.commentPages.push(initial);
      const loading: Promise<void> = model.loadComments();
      initial.finish(p2CommentPage(['first'], 'next')); await loading;
      const older: P2Deferred<Result<CommentPageResult>> = new P2Deferred<Result<CommentPageResult>>();
      const newer: P2Deferred<Result<CommentPageResult>> = new P2Deferred<Result<CommentPageResult>>();
      repository.commentPages.push(older, newer);
      const pagination: Promise<void> = model.loadMoreComments();
      const refresh: Promise<void> = model.loadComments();
      newer.finish(p2CommentPage(['fresh'])); await refresh;
      older.finish(p2CommentPage(['stale'])); await pagination;
      expect(model.comments.length).assertEqual(1); expect(model.comments[0].id).assertEqual('fresh');
    });
    it('invalidated_notification_open_cannot_navigate_or_unlock_a_new_open', 0, async (): Promise<void> => {
      const repository: P2StateRepository = new P2StateRepository();
      const old: P2Deferred<Result<WeiboPost>> = new P2Deferred<Result<WeiboPost>>();
      const next: P2Deferred<Result<WeiboPost>> = new P2Deferred<Result<WeiboPost>>();
      repository.details.set('old', old); repository.details.set('next', next);
      const model: NotificationPostViewModel = new NotificationPostViewModel(repository);
      const first: Promise<Result<WeiboPost>> = model.open('old'); model.invalidate();
      const second: Promise<Result<WeiboPost>> = model.open('next');
      old.finish(Result.ok<WeiboPost>(p2Post('old')));
      expect((await first).failureKind).assertEqual(ApiFailureKind.AUTH_EXPIRED);
      expect(model.openingPostId).assertEqual('next');
      next.finish(Result.ok<WeiboPost>(p2Post('next')));
      expect((await second).data?.id).assertEqual('next');
    });
    it('virtual_message_keys_resolve_the_same_message_after_prepend', 0, (): void => {
      const a: DirectMessage = new DirectMessage(); a.id = 'A';
      const b: DirectMessage = new DirectMessage(); b.id = 'B';
      expect(ListItemKeys.messages([a, b])[1]).assertEqual('B');
      expect(ListItemKeys.messageAtKey([a, b], 0, 'B')).assertEqual(b);
      expect(ListItemKeys.messageAtKey([a, b], 1, 'missing') === undefined).assertTrue();
    });
  });
}
