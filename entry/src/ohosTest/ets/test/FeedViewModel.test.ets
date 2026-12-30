import { describe, expect, it } from '@ohos/hypium';
import { ApiFailureKind, FeedKind, LoadState, PageResult, Result, WeiboPost } from '../../../main/ets/model/WeiboModels';
import { FeedRepository, FeedViewModel } from '../../../main/ets/viewmodel/FeedViewModel';

class FeedTestCall {
  readonly kind: FeedKind;
  readonly page: number;
  readonly cursor: string;

  constructor(kind: FeedKind, page: number, cursor: string) {
    this.kind = kind;
    this.page = page;
    this.cursor = cursor;
  }
}

class FeedTestDeferred {
  readonly response: Promise<Result<PageResult<WeiboPost>>>;
  private complete: (result: Result<PageResult<WeiboPost>>) => void =
    (_result: Result<PageResult<WeiboPost>>): void => {};

  constructor() {
    this.response = new Promise<Result<PageResult<WeiboPost>>>(
      (resolve: (result: Result<PageResult<WeiboPost>>) => void): void => {
        this.complete = resolve;
      });
  }

  finish(result: Result<PageResult<WeiboPost>>): void {
    this.complete(result);
  }
}

class FeedTestRepository implements FeedRepository {
  readonly calls: FeedTestCall[] = [];
  private readonly responses: Promise<Result<PageResult<WeiboPost>>>[] = [];

  enqueue(result: Result<PageResult<WeiboPost>>): void {
    this.responses.push(Promise.resolve<Result<PageResult<WeiboPost>>>(result));
  }

  defer(): FeedTestDeferred {
    const pending: FeedTestDeferred = new FeedTestDeferred();
    this.responses.push(pending.response);
    return pending;
  }

  async feed(kind: FeedKind, page: number, cursor: string): Promise<Result<PageResult<WeiboPost>>> {
    const index: number = this.calls.length;
    this.calls.push(new FeedTestCall(kind, page, cursor));
    const response: Promise<Result<PageResult<WeiboPost>>> | undefined = this.responses[index];
    return response === undefined ? Result.fail<PageResult<WeiboPost>>('missing test response') : await response;
  }
}

function feedTestPost(id: string, date: string = ''): WeiboPost {
  const post: WeiboPost = new WeiboPost();
  post.id = id;
  post.createdAt = date;
  return post;
}

function feedTestPage(ids: string[], cursor: string = '', hasMore: boolean = false): Result<PageResult<WeiboPost>> {
  return Result.ok<PageResult<WeiboPost>>(new PageResult<WeiboPost>(
    ids.map((id: string): WeiboPost => feedTestPost(id)), cursor, hasMore));
}

export default function feedViewModelTest() {
  describe('FeedViewModel', () => {
    it('startup_waits_for_settings_and_session_then_requests_following_once', 0, async (): Promise<void> => {
      const repo = new FeedTestRepository();
      repo.enqueue(feedTestPage(['a']));
      const model = new FeedViewModel(repo);
      await model.startHome();
      await model.startHome('following');
      expect(repo.calls.length).assertEqual(0);
      model.setAccount('a');
      await model.startHome('following', true);
      await model.startHome('hot', false);
      expect(repo.calls.length).assertEqual(1);
      expect(repo.calls[0].kind).assertEqual(FeedKind.FOLLOWING);
      expect(model.kind).assertEqual(FeedKind.FOLLOWING);
    });

    it('startup_guest_or_failed_session_uses_hot_without_later_switch', 0, async (): Promise<void> => {
      const repo = new FeedTestRepository();
      repo.enqueue(feedTestPage(['a']));
      const model = new FeedViewModel(repo);
      await model.startHome(undefined, false);
      expect(repo.calls.length).assertEqual(0);
      await model.startHome('following', false);
      await model.startHome('following', true);
      expect(repo.calls.length).assertEqual(1);
      expect(repo.calls[0].kind).assertEqual(FeedKind.HOT);
    });

    it('startup_hot_does_not_wait_and_late_settings_preserve_manual_choice', 0, async (): Promise<void> => {
      const repo = new FeedTestRepository();
      repo.enqueue(feedTestPage(['a']));
      repo.enqueue(feedTestPage(['b']));
      const model = new FeedViewModel(repo);
      await model.startHome('hot');
      expect(repo.calls[0].kind).assertEqual(FeedKind.HOT);
      const manual = new FeedViewModel(repo);
      await manual.select(FeedKind.FOLLOWING);
      await manual.startHome('hot', true);
      expect(manual.kind).assertEqual(FeedKind.FOLLOWING);
      expect(repo.calls.length).assertEqual(2);
    });

    it('hot_switch_detaches_nested_account_fields_and_ignores_old_page', 0, async (): Promise<void> => {
      const repo = new FeedTestRepository();
      repo.enqueue(feedTestPage(['a'], 'old', true));
      const pending = repo.defer();
      const fresh = repo.defer();
      const model = new FeedViewModel(repo);
      await model.select(FeedKind.HOT);
      const post = model.hot.posts[0];
      post.liked = true;
      post.user.following = true;
      post.repost = feedTestPost('nested');
      post.repost.favorited = true;
      const load = model.loadMore();
      model.setAccount('b');
      pending.finish(feedTestPage(['late']));
      await load;
      expect(model.hot.posts.length).assertEqual(1);
      expect(model.hot.posts[0].liked).assertFalse();
      expect(model.hot.posts[0].user.following).assertFalse();
      expect(model.hot.posts[0].repost?.favorited).assertFalse();
      expect(post.liked).assertTrue();
      expect(repo.calls[2].cursor).assertEqual('');
      fresh.finish(feedTestPage(['new']));
      await fresh.response;
    });

    it('hot_stops_on_duplicate_page_or_stalled_cursor_but_supports_page_numbers', 0, async (): Promise<void> => {
      const repo = new FeedTestRepository();
      repo.enqueue(feedTestPage(['a'], '', true));
      repo.enqueue(feedTestPage(['b'], '', true));
      repo.enqueue(feedTestPage(['b'], 'next', true));
      repo.enqueue(feedTestPage(['c'], 'same', true));
      repo.enqueue(feedTestPage(['d'], 'same', true));
      const model = new FeedViewModel(repo);
      await model.refresh();
      await model.loadMore();
      expect(model.hasMore).assertTrue();
      await model.loadMore();
      expect(model.hasMore).assertFalse();
      await model.refresh();
      await model.loadMore();
      expect(model.posts.length).assertEqual(2);
      expect(model.hasMore).assertFalse();
    });

    it('hot_pagination_preserves_auth_and_rate_limit_metadata', 0, async (): Promise<void> => {
      const repository: FeedTestRepository = new FeedTestRepository();
      const model: FeedViewModel = new FeedViewModel(repository);
      repository.enqueue(feedTestPage(['a'], 'since', true)); await model.refresh();
      repository.enqueue(Result.fail<PageResult<WeiboPost>>('', false, ApiFailureKind.AUTH_EXPIRED, 200));
      await model.loadMore();
      expect(model.hot.loadMoreAuthRequired).assertTrue();
      expect(model.hot.loadMoreFailure?.failureKind).assertEqual(ApiFailureKind.AUTH_EXPIRED);
      expect(model.hot.posts[0].id).assertEqual('a');
      repository.enqueue(Result.fail<PageResult<WeiboPost>>('', false, ApiFailureKind.RATE_LIMITED, 429, '', 12000));
      await model.loadMore();
      expect(model.hot.loadMoreFailure?.retryAfterMs).assertEqual(12000);
      expect(repository.calls[1].cursor).assertEqual(repository.calls[2].cursor);
      expect(repository.calls[1].page).assertEqual(repository.calls[2].page);
      repository.enqueue(feedTestPage(['b'])); await model.loadMore();
      expect(model.hot.loadMoreFailure).assertUndefined();
      expect(model.hot.posts.length).assertEqual(2);
    });
    it('fetches_each_category_once_and_preserves_both_reading_positions', 0, async (): Promise<void> => {
      const repository: FeedTestRepository = new FeedTestRepository();
      repository.enqueue(feedTestPage(['hot']));
      repository.enqueue(feedTestPage(['following']));
      const model: FeedViewModel = new FeedViewModel(repository);
      await model.ensureLoaded();
      model.rememberScrollOffset(FeedKind.HOT, 1640);
      await model.select(FeedKind.FOLLOWING);
      model.rememberScrollOffset(FeedKind.FOLLOWING, 420);
      await model.select(FeedKind.HOT);
      await model.select(FeedKind.HOT);
      expect(model.posts[0].id).assertEqual('hot');
      expect(model.current.scrollOffsetVp).assertEqual(1640);
      await model.select(FeedKind.FOLLOWING);
      expect(model.posts[0].id).assertEqual('following');
      expect(model.current.scrollOffsetVp).assertEqual(420);
      expect(repository.calls.length).assertEqual(2);
    });

    it('caches_empty_results_and_failed_initial_loads_until_explicit_retry', 0, async (): Promise<void> => {
      const repository: FeedTestRepository = new FeedTestRepository();
      repository.enqueue(feedTestPage([]));
      repository.enqueue(Result.fail<PageResult<WeiboPost>>('offline'));
      repository.enqueue(feedTestPage(['retry']));
      const model: FeedViewModel = new FeedViewModel(repository);
      await model.select(FeedKind.HOT);
      await model.select(FeedKind.FOLLOWING);
      await model.select(FeedKind.HOT);
      expect(model.state).assertEqual(LoadState.EMPTY);
      await model.select(FeedKind.FOLLOWING);
      await model.ensureLoaded();
      expect(repository.calls.length).assertEqual(2);
      expect(model.state).assertEqual(LoadState.ERROR);
      expect(model.errorMessage).assertEqual('offline');
      await model.refresh();
      expect(repository.calls.length).assertEqual(3);
      expect(model.posts[0].id).assertEqual('retry');
      expect(model.state).assertEqual(LoadState.READY);
    });

    it('resumes_each_category_with_its_own_page_and_cursor', 0, async (): Promise<void> => {
      const repository: FeedTestRepository = new FeedTestRepository();
      repository.enqueue(feedTestPage(['hot-1'], 'hot-cursor-1', true));
      repository.enqueue(feedTestPage(['following-1'], 'following-cursor-1', true));
      repository.enqueue(feedTestPage(['hot-1', 'hot-2'], 'hot-cursor-2', true));
      repository.enqueue(feedTestPage(['following-2'], 'following-cursor-2', false));
      const model: FeedViewModel = new FeedViewModel(repository);
      await model.select(FeedKind.HOT);
      await model.select(FeedKind.FOLLOWING);
      await model.select(FeedKind.HOT);
      await model.loadMore();
      await model.select(FeedKind.FOLLOWING);
      await model.loadMore();
      expect(repository.calls.length).assertEqual(4);
      expect(repository.calls[2].kind).assertEqual(FeedKind.HOT);
      expect(repository.calls[2].page).assertEqual(2);
      expect(repository.calls[2].cursor).assertEqual('hot-cursor-1');
      expect(repository.calls[3].kind).assertEqual(FeedKind.FOLLOWING);
      expect(repository.calls[3].page).assertEqual(2);
      expect(repository.calls[3].cursor).assertEqual('following-cursor-1');
      expect(model.hot.posts.length).assertEqual(2);
      expect(model.following.posts.length).assertEqual(2);
      expect(model.hot.hasMore).assertTrue();
      expect(model.following.hasMore).assertFalse();
    });

    it('coalesces_selection_during_loading_and_routes_out_of_order_responses', 0,
      async (): Promise<void> => {
        const repository: FeedTestRepository = new FeedTestRepository();
        const hot: FeedTestDeferred = repository.defer();
        const following: FeedTestDeferred = repository.defer();
        const model: FeedViewModel = new FeedViewModel(repository);
        const hotLoad: Promise<void> = model.select(FeedKind.HOT);
        const followingLoad: Promise<void> = model.select(FeedKind.FOLLOWING);
        await model.select(FeedKind.HOT);
        expect(repository.calls.length).assertEqual(2);
        following.finish(feedTestPage(['following']));
        await followingLoad;
        expect(model.kind).assertEqual(FeedKind.HOT);
        expect(model.posts.length).assertEqual(0);
        expect(model.following.posts[0].id).assertEqual('following');
        hot.finish(feedTestPage(['hot']));
        await hotLoad;
        expect(model.posts[0].id).assertEqual('hot');
        await model.select(FeedKind.FOLLOWING);
        expect(repository.calls.length).assertEqual(2);
      });

    it('finishes_in_flight_pagination_in_its_original_hidden_category', 0, async (): Promise<void> => {
      const repository: FeedTestRepository = new FeedTestRepository();
      repository.enqueue(feedTestPage(['hot-1'], 'h1', true));
      const pagination: FeedTestDeferred = repository.defer();
      repository.enqueue(feedTestPage(['following']));
      const model: FeedViewModel = new FeedViewModel(repository);
      await model.select(FeedKind.HOT);
      const nextPage: Promise<void> = model.loadMore();
      await model.select(FeedKind.FOLLOWING);
      pagination.finish(feedTestPage(['hot-2'], 'h2', false));
      await nextPage;
      expect(model.posts[0].id).assertEqual('following');
      expect(model.hot.posts.length).assertEqual(2);
      expect(model.hot.loadingMore).assertFalse();
      await model.select(FeedKind.HOT);
      expect(repository.calls.length).assertEqual(3);
      expect(model.posts[1].id).assertEqual('hot-2');
    });

    it('does_not_start_pagination_from_a_hidden_panel', 0, async (): Promise<void> => {
      const repository: FeedTestRepository = new FeedTestRepository();
      repository.enqueue(feedTestPage(['hot'], 'h', true));
      repository.enqueue(feedTestPage(['following']));
      const model: FeedViewModel = new FeedViewModel(repository);
      await model.select(FeedKind.HOT);
      await model.select(FeedKind.FOLLOWING);
      await model.loadMore(FeedKind.HOT);
      expect(repository.calls.length).assertEqual(2);
      expect(model.hot.loadingMore).assertFalse();
    });

    it('new_refresh_wins_over_an_older_first_page_response', 0, async (): Promise<void> => {
      const repository: FeedTestRepository = new FeedTestRepository();
      const old: FeedTestDeferred = repository.defer();
      const fresh: FeedTestDeferred = repository.defer();
      const model: FeedViewModel = new FeedViewModel(repository);
      const oldLoad: Promise<void> = model.refresh();
      const freshLoad: Promise<void> = model.refresh();
      fresh.finish(feedTestPage(['fresh']));
      await freshLoad;
      old.finish(feedTestPage(['old']));
      await oldLoad;
      expect(model.posts[0].id).assertEqual('fresh');
      expect(model.state).assertEqual(LoadState.READY);
      expect(model.refreshing).assertFalse();
    });

    it('refresh_invalidates_in_flight_pagination', 0, async (): Promise<void> => {
      const repository: FeedTestRepository = new FeedTestRepository();
      repository.enqueue(feedTestPage(['old-first-page'], 'old-cursor', true));
      const pagination: FeedTestDeferred = repository.defer();
      repository.enqueue(feedTestPage(['new-first-page'], 'new-cursor', true));
      const model: FeedViewModel = new FeedViewModel(repository);
      await model.select(FeedKind.HOT);
      const nextPage: Promise<void> = model.loadMore();
      await model.refresh();
      pagination.finish(feedTestPage(['stale-second-page'], '', false));
      await nextPage;
      expect(model.posts.length).assertEqual(1);
      expect(model.posts[0].id).assertEqual('new-first-page');
      expect(model.current.page).assertEqual(1);
      expect(model.current.cursor).assertEqual('new-cursor');
      expect(model.loadingMore).assertFalse();
      expect(model.hasMore).assertTrue();
    });

    it('refresh_failure_keeps_previous_data_and_does_not_touch_the_other_category', 0,
      async (): Promise<void> => {
        const repository: FeedTestRepository = new FeedTestRepository();
        repository.enqueue(feedTestPage(['hot']));
        repository.enqueue(feedTestPage(['following']));
        repository.enqueue(Result.fail<PageResult<WeiboPost>>('offline'));
        const model: FeedViewModel = new FeedViewModel(repository);
        await model.select(FeedKind.HOT);
        await model.select(FeedKind.FOLLOWING);
        await model.select(FeedKind.HOT);
        await model.refresh();
        expect(model.posts[0].id).assertEqual('hot');
        expect(model.state).assertEqual(LoadState.ERROR);
        expect(model.refreshing).assertFalse();
        expect(model.following.posts[0].id).assertEqual('following');
        expect(model.following.state).assertEqual(LoadState.READY);
        await model.select(FeedKind.FOLLOWING);
        await model.select(FeedKind.HOT);
        expect(repository.calls.length).assertEqual(3);
      });

    it('pagination_failure_preserves_its_retry_cursor_across_switches', 0, async (): Promise<void> => {
      const repository: FeedTestRepository = new FeedTestRepository();
      repository.enqueue(feedTestPage(['hot-1'], 'h1', true));
      repository.enqueue(Result.fail<PageResult<WeiboPost>>('offline'));
      repository.enqueue(feedTestPage(['following']));
      repository.enqueue(feedTestPage(['hot-2'], 'h2', false));
      const model: FeedViewModel = new FeedViewModel(repository);
      await model.select(FeedKind.HOT);
      await model.loadMore();
      await model.select(FeedKind.FOLLOWING);
      await model.select(FeedKind.HOT);
      expect(model.loadMoreFailed).assertTrue();
      expect(model.current.page).assertEqual(1);
      await model.loadMore();
      expect(repository.calls[3].page).assertEqual(2);
      expect(repository.calls[3].cursor).assertEqual('h1');
      expect(model.posts.length).assertEqual(2);
      expect(model.loadMoreFailed).assertFalse();
    });

    it('keeps_following_sorted_and_stops_when_the_cursor_does_not_advance', 0,
      async (): Promise<void> => {
        const repository: FeedTestRepository = new FeedTestRepository();
        repository.enqueue(Result.ok<PageResult<WeiboPost>>(new PageResult<WeiboPost>([
          feedTestPost('older', '2026-12-01T08:00:00+08:00'),
          feedTestPost('newer', '2026-12-01T10:00:00+08:00')
        ], 'cursor', true)));
        repository.enqueue(Result.ok<PageResult<WeiboPost>>(new PageResult<WeiboPost>([
          feedTestPost('older', '2026-12-01T08:00:00+08:00'),
          feedTestPost('middle', '2026-12-01T09:00:00+08:00')
        ], 'cursor', true)));
        const model: FeedViewModel = new FeedViewModel(repository);
        await model.select(FeedKind.FOLLOWING);
        await model.loadMore();
        expect(model.posts.map((post: WeiboPost): string => post.id).join(',')).assertEqual('newer,middle,older');
        expect(model.hasMore).assertFalse();
        await model.loadMore();
        expect(repository.calls.length).assertEqual(2);
      });

    it('clears_hidden_following_and_rejects_its_previous_initial_request', 0, async (): Promise<void> => {
      const repository: FeedTestRepository = new FeedTestRepository();
      const old: FeedTestDeferred = repository.defer();
      repository.enqueue(feedTestPage(['hot']));
      repository.enqueue(feedTestPage(['new-account']));
      const model: FeedViewModel = new FeedViewModel(repository);
      const oldLoad: Promise<void> = model.select(FeedKind.FOLLOWING);
      await model.select(FeedKind.HOT);
      model.rememberScrollOffset(FeedKind.FOLLOWING, 1200);
      model.clearProtected();
      old.finish(feedTestPage(['old-account']));
      await oldLoad;
      expect(model.following.state).assertEqual(LoadState.IDLE);
      expect(model.following.posts.length).assertEqual(0);
      expect(model.following.scrollOffsetVp).assertEqual(0);
      expect(model.following.authRequired).assertFalse();
      expect(model.following.loadingMore).assertFalse();
      expect(model.posts[0].id).assertEqual('hot');
      await model.select(FeedKind.FOLLOWING);
      expect(repository.calls[2].page).assertEqual(1);
      expect(repository.calls[2].cursor).assertEqual('');
      expect(model.posts[0].id).assertEqual('new-account');
    });

    it('account_changes_invalidate_hidden_following_but_same_account_keeps_cache', 0,
      async (): Promise<void> => {
        const repository: FeedTestRepository = new FeedTestRepository();
        repository.enqueue(feedTestPage(['following'], 'f1', true));
        repository.enqueue(feedTestPage(['hot']));
        const model: FeedViewModel = new FeedViewModel(repository);
        model.setAccount('account-a');
        await model.select(FeedKind.FOLLOWING);
        model.rememberScrollOffset(FeedKind.FOLLOWING, 400);
        await model.select(FeedKind.HOT);
        model.setAccount('account-a');
        expect(model.following.posts.length).assertEqual(1);
        expect(model.following.scrollOffsetVp).assertEqual(400);
        model.setAccount('account-b');
        expect(model.kind).assertEqual(FeedKind.HOT);
        expect(model.hot.posts[0].id).assertEqual('hot');
        expect(model.following.posts.length).assertEqual(0);
        expect(model.following.scrollOffsetVp).assertEqual(0);
        expect(model.following.page).assertEqual(1);
        expect(model.following.cursor).assertEqual('');
        expect(model.following.hasMore).assertFalse();
        expect(model.following.state).assertEqual(LoadState.IDLE);
      });

    it('logout_invalidates_pending_following_pagination_without_losing_hot', 0,
      async (): Promise<void> => {
        const repository: FeedTestRepository = new FeedTestRepository();
        repository.enqueue(feedTestPage(['following'], 'f1', true));
        const pagination: FeedTestDeferred = repository.defer();
        repository.enqueue(feedTestPage(['hot']));
        const model: FeedViewModel = new FeedViewModel(repository);
        model.setAccount('account-a');
        await model.select(FeedKind.FOLLOWING);
        const nextPage: Promise<void> = model.loadMore();
        await model.select(FeedKind.HOT);
        model.setAccount('');
        pagination.finish(feedTestPage(['old-account-second-page'], 'f2', true));
        await nextPage;
        expect(model.following.posts.length).assertEqual(0);
        expect(model.following.loadingMore).assertFalse();
        expect(model.following.state).assertEqual(LoadState.IDLE);
        expect(model.hot.posts[0].id).assertEqual('hot');
      });
  });
}
