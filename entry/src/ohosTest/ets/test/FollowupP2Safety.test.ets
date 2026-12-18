import { WeiboHttpClient } from '../../../main/ets/service/WeiboHttpClient';
import { image } from '@kit.ImageKit';
import { PostInteractionViewModel, PostInteractionRepository } from '../../../main/ets/viewmodel/PostInteractionViewModel';
import { ProfileViewModel, ProfileRepository } from '../../../main/ets/viewmodel/ProfileViewModel';
import { describe, it, expect } from '@ohos/hypium';
import { http } from '@kit.NetworkKit';
import { ApiFailureKind, LoadState, PageResult, Result, SearchKind, WeiboPost, WeiboUser } from '../../../main/ets/model/WeiboModels';
import { SearchRepository, SearchViewModel, searchViewModel } from '../../../main/ets/viewmodel/SearchViewModel';
import { AuthViewModel, AuthSessionRepository } from '../../../main/ets/viewmodel/AuthViewModel';
import { AccountManager, accountManager } from '../../../main/ets/service/AccountManager';
import { VideoProgressService } from '../../../main/ets/service/VideoProgressService';
import { WeiboRepository } from '../../../main/ets/service/WeiboRepository';
import { WeiboSession } from '../../../main/ets/service/WeiboSession';
import { WeiboWriteOperation, WriteVerificationSnapshot, WriteOperationGuard } from '../../../main/ets/service/WriteOperationGuard';
import { ComposeViewModel } from '../../../main/ets/viewmodel/ComposeViewModel';
import { ComposeMediaAttachment } from '../../../main/ets/model/ComposeMediaModels';
import { NotificationPostViewModel, NotificationPostRepository } from '../../../main/ets/viewmodel/NotificationPostViewModel';
import { AnimatedImageFrames, AnimatedImageService, AnimatedImageRequest } from '../../../main/ets/service/AnimatedImageService';
import { AnimatedImageLimits } from '../../../main/ets/common/constants/AnimatedImageLimits';
import { MediaRequestCancellation } from '../../../main/ets/service/MediaRequestCancellation';
import { SecureMediaClient, SecureMediaResponse, SecureMediaTransport } from '../../../main/ets/service/SecureMediaTransport';

class FollowupDeferred<T> {
  readonly promise: Promise<T>;
  private complete: (value: T) => void = (_value: T): void => {};
  constructor() { this.promise = new Promise<T>((resolve): void => { this.complete = resolve; }); }
  finish(value: T): void { this.complete(value); }
}
class FollowupSearchRepository implements SearchRepository {
  readonly pages: FollowupDeferred<Result<PageResult<WeiboPost>>>[] = [];
  async search(_text: string, _page: number, _kind: SearchKind): Promise<Result<PageResult<WeiboPost>>> {
    const next: FollowupDeferred<Result<PageResult<WeiboPost>>> = new FollowupDeferred<Result<PageResult<WeiboPost>>>();
    this.pages.push(next); return await next.promise;
  }
}
class FollowupAuthRepository extends WeiboRepository implements AuthSessionRepository {}
class FollowupLogoutManager extends AccountManager {
  async logoutActive(): Promise<boolean> { return true; }
}
class FollowupPostRepository extends WeiboRepository implements NotificationPostRepository {
  readonly pages: FollowupDeferred<Result<WeiboPost>>[] = [];
  async postDetail(_id: string): Promise<Result<WeiboPost>> {
    const next: FollowupDeferred<Result<WeiboPost>> = new FollowupDeferred<Result<WeiboPost>>();
    this.pages.push(next); return await next.promise;
  }
}
class FollowupAnimationLoader {
  readonly started: string[] = [];
  readonly work: Map<string, FollowupDeferred<AnimatedImageFrames | undefined>> = new Map<string, FollowupDeferred<AnimatedImageFrames | undefined>>();
  async load(url: string, cancellation: MediaRequestCancellation): Promise<AnimatedImageFrames | undefined> {
    this.started.push(url);
    const next: FollowupDeferred<AnimatedImageFrames | undefined> = new FollowupDeferred<AnimatedImageFrames | undefined>();
    this.work.set(url, next);
    return await cancellation.race<AnimatedImageFrames | undefined>(next.promise, undefined);
  }
  service(): AnimatedImageService {
    return new AnimatedImageService((url: string, _side: number, _budget: number,
      cancellation: MediaRequestCancellation): Promise<AnimatedImageFrames | undefined> => this.load(url, cancellation));
  }
}
class FollowupInteractionRepository extends WeiboRepository implements PostInteractionRepository, ProfileRepository {
  liked: boolean = false;
  followed: boolean = false;
  favorited: boolean = false;
  async postDetail(_id: string): Promise<Result<WeiboPost>> { return Result.fail<WeiboPost>(''); }
  async like(_id: string, liked: boolean): Promise<Result<boolean>> { this.liked = liked; return Result.ok<boolean>(true); }
  async follow(_id: string, following: boolean): Promise<Result<boolean>> { this.followed = following; return Result.ok<boolean>(true); }
  async favorite(_id: string, favorited: boolean): Promise<Result<boolean>> { this.favorited = favorited; return Result.ok<boolean>(true); }
}
class FollowupVerifyRepository extends WeiboRepository {
  readonly verifiedPost: WeiboPost = new WeiboPost();
  constructor(guard: WriteOperationGuard) { super(new WeiboHttpClient(), guard); }
  async postInteractionSnapshot(_id: string): Promise<Result<WeiboPost>> { return Result.ok<WeiboPost>(this.verifiedPost); }
}
class FollowupOwnedFrames extends AnimatedImageFrames {
  releaseCalls: number = 0;
  readonly releasedSignal: FollowupDeferred<boolean> = new FollowupDeferred<boolean>();
  async release(): Promise<void> { this.releaseCalls++; await super.release(); this.releasedSignal.finish(true); }
}
class FollowupMediaClient extends SecureMediaClient {
  calls: number = 0;
  async fetch(_url: string, _method: http.RequestMethod, _cookie: string, _bytes: number,
    cancellation?: MediaRequestCancellation): Promise<SecureMediaResponse> {
    this.calls++;
    const pending: FollowupDeferred<SecureMediaResponse> = new FollowupDeferred<SecureMediaResponse>();
    return cancellation === undefined ? await pending.promise :
      await cancellation.race<SecureMediaResponse>(pending.promise, new SecureMediaResponse(0));
  }
}
function followupPage(id: string): Result<PageResult<WeiboPost>> {
  const post: WeiboPost = new WeiboPost(); post.id = id; post.text = 'sample'; post.liked = true;
  return Result.ok<PageResult<WeiboPost>>(new PageResult<WeiboPost>([post], '', false));
}
async function followupTick(): Promise<void> {
  for (let index: number = 0; index < 12; index++) { await Promise.resolve<void>(undefined); }
}

export default function followupP2SafetyTest(): void {
  describe('FollowupP2Safety', (): void => {
    it('typing_a_new_query_invalidates_the_pending_page', 0, async (): Promise<void> => {
      const repo = new FollowupSearchRepository();
      const model = new SearchViewModel(repo);
      const old = model.search('sample');
      model.updateQuery('next');
      repo.pages[0].finish(followupPage('old'));
      await old;
      expect(model.posts.length).assertEqual(0);
      expect(model.query).assertEqual('next');
      expect(model.state).assertEqual(LoadState.IDLE);
    });
    it('search_account_change_discards_pending_results_and_can_start_a_new_search', 0, async (): Promise<void> => {
      const repository: FollowupSearchRepository = new FollowupSearchRepository();
      const model: SearchViewModel = new SearchViewModel(repository);
      model.setAccount('A'); model.query = 'sample';
      const old: Promise<void> = model.search('sample');
      model.setAccount('B');
      expect(model.query).assertEqual('');
      const fresh: Promise<void> = model.search('sample');
      repository.pages[0].finish(followupPage('A'));
      await old;
      expect(model.posts.length).assertEqual(0);
      expect(model.state).assertEqual(LoadState.LOADING);
      repository.pages[1].finish(followupPage('B'));
      await fresh;
      expect(model.posts[0].id).assertEqual('B');
      expect(model.query).assertEqual('sample');
    });
    it('search_session_change_is_safe_without_a_page_account_callback', 0, async (): Promise<void> => {
      const repository: FollowupSearchRepository = new FollowupSearchRepository();
      const model: SearchViewModel = new SearchViewModel(repository);
      const pending: Promise<void> = model.search('sample');
      WeiboSession.invalidateRequests();
      repository.pages[0].finish(followupPage('old'));
      await pending;
      expect(model.posts.length).assertEqual(0);
      expect(model.state).assertEqual(LoadState.IDLE);
      expect(model.hasMore).assertFalse();
    });
    it('logout_clears_already_visible_global_search_data', 0, async (): Promise<void> => {
      searchViewModel.setAccount('A');
      searchViewModel.posts = followupPage('A').data?.items ?? [];
      searchViewModel.state = LoadState.READY;
      const auth: AuthViewModel = new AuthViewModel(new FollowupLogoutManager(), new FollowupAuthRepository(), new VideoProgressService());
      auth.loggedIn = true; auth.userId = 'A';
      expect(await auth.logout()).assertTrue();
      expect(searchViewModel.posts.length).assertEqual(0);
      expect(searchViewModel.state).assertEqual(LoadState.IDLE);
    });
    it('verified_publish_consumes_only_the_original_matching_draft', 0, (): void => {
      const model: ComposeViewModel = new ComposeViewModel();
      model.text = 'original';
      const attachment: ComposeMediaAttachment = new ComposeMediaAttachment('fixture', '', '', 'fixture.png', 'image/png');
      attachment.pictureId = 'picture';
      model.attachments = [attachment];
      const operation: WeiboWriteOperation = new WeiboWriteOperation(accountManager.activeUserId,
        'publish', '', JSON.stringify(['original', ['picture']]));
      model.text = 'edited'; model.completeVerified(operation);
      expect(model.text).assertEqual('edited');
      expect(model.attachments.length).assertEqual(1);
      model.text = 'original'; model.completeVerified(operation);
      expect(model.text).assertEqual('');
      expect(model.attachments.length).assertEqual(0);
    });
    it('notification_scope_invalidation_does_not_navigate_or_unlock_a_new_request', 0, async (): Promise<void> => {
      const repository: FollowupPostRepository = new FollowupPostRepository();
      const model: NotificationPostViewModel = new NotificationPostViewModel(repository);
      const old: Promise<Result<WeiboPost>> = model.open('comment');
      model.invalidate();
      const fresh: Promise<Result<WeiboPost>> = model.open('like');
      repository.pages[0].finish(Result.ok<WeiboPost>(new WeiboPost()));
      expect((await old).success).assertFalse();
      expect(model.openingPostId).assertEqual('like');
      repository.pages[1].finish(Result.ok<WeiboPost>(new WeiboPost()));
      expect((await fresh).success).assertTrue();
    });
    it('verified_like_and_favorite_state_drives_the_next_reverse_operation', 0, async (): Promise<void> => {
      const repository: FollowupInteractionRepository = new FollowupInteractionRepository();
      const model: PostInteractionViewModel = new PostInteractionViewModel(repository);
      const post: WeiboPost = new WeiboPost(); post.id = 'verified-post';
      const snapshot: WriteVerificationSnapshot = new WriteVerificationSnapshot('read from server');
      snapshot.liked = true; snapshot.favorited = true; snapshot.likesCount = 9;
      model.syncVerified(post, snapshot);
      expect(model.liked(post)).assertTrue();
      expect(model.favorited(post)).assertTrue();
      await model.toggleLike(post); await model.toggleFavorite(post);
      expect(repository.liked).assertTrue();
      expect(repository.favorited).assertTrue();
      expect(model.liked(post)).assertFalse();
      expect(model.favorited(post)).assertFalse();
    });
    it('verifying_a_like_does_not_roll_back_a_newer_favorite_receipt', 0, async (): Promise<void> => {
      const guard: WriteOperationGuard = new WriteOperationGuard();
      const repository: FollowupVerifyRepository = new FollowupVerifyRepository(guard);
      repository.verifiedPost.id = 'scope-post'; repository.verifiedPost.liked = true;
      repository.verifiedPost.favorited = false;
      const operation: WeiboWriteOperation = new WeiboWriteOperation(accountManager.activeUserId, 'like', 'scope-post', 'false');
      await guard.run<boolean>(operation, async (): Promise<Result<boolean>> => Result.fail<boolean>('', false, ApiFailureKind.NETWORK));
      const verified: Result<WriteVerificationSnapshot> = await repository.verifyWrite(operation.key);
      expect(verified.success).assertTrue();
      expect(verified.data?.favorited).assertUndefined();
      const post: WeiboPost = new WeiboPost(); post.id = 'scope-post'; post.favorited = true;
      const interactions: PostInteractionViewModel = new PostInteractionViewModel();
      if (verified.data !== undefined) { interactions.syncVerified(post, verified.data); }
      expect(interactions.favorited(post)).assertTrue();
      expect(interactions.liked(post)).assertTrue();
    });
    it('verified_follow_is_applied_only_to_its_target_and_then_can_be_unfollowed', 0, async (): Promise<void> => {
      const repository: FollowupInteractionRepository = new FollowupInteractionRepository();
      const model: ProfileViewModel = new ProfileViewModel(repository);
      model.user = new WeiboUser(); model.user.id = 'target';
      const snapshot: WriteVerificationSnapshot = new WriteVerificationSnapshot('read from server');
      snapshot.following = true; snapshot.followersCount = 10;
      model.syncVerified('different', snapshot); expect(model.user.following).assertFalse();
      model.syncVerified('target', snapshot); expect(model.user.following).assertTrue();
      await model.toggleFollow();
      expect(repository.followed).assertTrue();
      expect(model.user.following).assertFalse();
    });
    it('cancellation_is_idempotent_and_unregisters_listeners', 0, async (): Promise<void> => {
      const signal: MediaRequestCancellation = new MediaRequestCancellation();
      let calls: number = 0;
      signal.onCancel((): void => { throw new Error('fixture abort failure'); });
      signal.onCancel((): void => { calls++; });
      const remove: () => void = signal.onCancel((): void => { calls += 10; });
      remove();
      const pending: FollowupDeferred<number> = new FollowupDeferred<number>();
      const waiting: Promise<number> = signal.race<number>(pending.promise, -1);
      signal.cancel(); signal.cancel();
      expect(await waiting).assertEqual(-1);
      expect(calls).assertEqual(1);
    });
    it('offscreen_queued_animation_is_never_dispatched', 0, async (): Promise<void> => {
      const loader: FollowupAnimationLoader = new FollowupAnimationLoader(); const service: AnimatedImageService = loader.service();
      const first: AnimatedImageRequest = service.request('https://example.com/first.gif', 100, 1024);
      const second: AnimatedImageRequest = service.request('https://example.com/second.gif', 100, 1024);
      const stale: AnimatedImageRequest = service.request('https://example.com/stale.gif', 100, 1024);
      stale.cancel();
      const visible: AnimatedImageRequest = service.request('https://example.com/visible.gif', 100, 1024);
      first.cancel(); await followupTick();
      expect(loader.started.includes('https://example.com/stale.gif')).assertFalse();
      expect(loader.started.includes('https://example.com/visible.gif')).assertTrue();
      expect(await stale.promise).assertUndefined();
      second.cancel(); visible.cancel(); await followupTick();
    });
    it('animation_queue_is_bounded_and_evicts_old_waiters', 0, async (): Promise<void> => {
      const loader: FollowupAnimationLoader = new FollowupAnimationLoader(); const service: AnimatedImageService = loader.service();
      const handles: AnimatedImageRequest[] = [];
      for (let index: number = 0; index < AnimatedImageLimits.WAITING_LOADS + 3; index++) {
        handles.push(service.request('https://example.com/' + index.toString() + '.gif', 100, 1024));
      }
      expect(await handles[2].promise).assertUndefined();
      expect(loader.started.length).assertEqual(2);
      handles.forEach((handle: AnimatedImageRequest): void => handle.cancel());
      await followupTick();
    });
    it('cancelling_one_running_animation_keeps_other_consumers_alive', 0, async (): Promise<void> => {
      const loader: FollowupAnimationLoader = new FollowupAnimationLoader(); const service: AnimatedImageService = loader.service();
      const first: AnimatedImageRequest = service.request('https://example.com/a.gif', 100, 1024);
      const second: AnimatedImageRequest = service.request('https://example.com/b.gif', 100, 1024);
      first.cancel(); await followupTick();
      expect(await first.promise).assertUndefined();
      const frames: AnimatedImageFrames = new AnimatedImageFrames([], [], service, 0);
      loader.work.get('https://example.com/b.gif')?.finish(frames);
      expect(await second.promise).assertEqual(frames);
      await frames.release(); await frames.release();
    });
    it('cancelled_decode_routes_late_native_frames_through_release', 0, async (): Promise<void> => {
      const pending: FollowupDeferred<AnimatedImageFrames | undefined> = new FollowupDeferred<AnimatedImageFrames | undefined>();
      const service: AnimatedImageService = new AnimatedImageService((_url: string, _side: number, _budget: number,
        _signal: MediaRequestCancellation): Promise<AnimatedImageFrames | undefined> => pending.promise);
      const pixels: ArrayBuffer = new ArrayBuffer(16);
      const pixelMap: image.PixelMap = await image.createPixelMap(pixels,
        { size: { width: 2, height: 2 }, pixelFormat: image.PixelMapFormat.RGBA_8888 });
      const frames: FollowupOwnedFrames = new FollowupOwnedFrames([pixelMap], [100], service, 0);
      const handle: AnimatedImageRequest = service.request('https://example.com/native.gif', 100, 1024);
      handle.cancel(); pending.finish(frames);
      expect(await handle.promise).assertUndefined();
      expect(await frames.releasedSignal.promise).assertTrue();
      expect(frames.releaseCalls).assertEqual(1);
    });
    it('media_cancellation_settles_pending_fetch_without_following_redirects', 0, async (): Promise<void> => {
      const client: FollowupMediaClient = new FollowupMediaClient();
      const transport: SecureMediaTransport = new SecureMediaTransport(client, async (_url: string): Promise<string> => '');
      const signal: MediaRequestCancellation = new MediaRequestCancellation();
      const pending: Promise<ArrayBuffer | undefined> = transport.download('https://example.com/a.gif', 1024, signal);
      await followupTick(); signal.cancel();
      expect(await pending).assertUndefined();
      expect(client.calls).assertEqual(1);
    });
  });
}
