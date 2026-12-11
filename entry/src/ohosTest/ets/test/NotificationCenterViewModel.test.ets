import { describe, expect, it } from '@ohos/hypium';
import { NotificationKind, NotificationPageResult, NotificationUnreadCounts, WeiboNotification } from '../../../main/ets/model/NotificationModels';
import { ApiFailureKind, LoadState, Result } from '../../../main/ets/model/WeiboModels';
import { NotificationCenterRepository, NotificationCenterViewModel } from '../../../main/ets/viewmodel/NotificationCenterViewModel';
import { TestPendingResult, TestResultQueue } from './TestResultQueue';

class NotificationTestCall {
  readonly kind: NotificationKind;
  readonly page: number;
  readonly cursor: string;
  constructor(kind: NotificationKind, page: number, cursor: string) {
    this.kind = kind;
    this.page = page;
    this.cursor = cursor;
  }
}

class NotificationTestRepository implements NotificationCenterRepository {
  readonly calls: NotificationTestCall[] = [];
  unreadCalls: number = 0;
  readonly pages: TestResultQueue<NotificationPageResult> = new TestResultQueue<NotificationPageResult>();
  readonly unread: TestResultQueue<NotificationUnreadCounts> = new TestResultQueue<NotificationUnreadCounts>();
  async notifications(kind: NotificationKind, page: number, cursor: string = ''): Promise<Result<NotificationPageResult>> {
    this.calls.push(new NotificationTestCall(kind, page, cursor));
    return await this.pages.next();
  }
  async notificationUnreadCounts(): Promise<Result<NotificationUnreadCounts>> {
    this.unreadCalls++;
    return await this.unread.next();
  }
}

function notificationPage(ids: string[], next: number = 2, more: boolean = false,
  cursor: string = ''): Result<NotificationPageResult> {
  const items: WeiboNotification[] = ids.map((id: string): WeiboNotification => {
    const item: WeiboNotification = new WeiboNotification();
    item.id = id;
    return item;
  });
  return Result.ok<NotificationPageResult>(new NotificationPageResult(items, next, more, cursor));
}

export default function notificationCenterViewModelTest(): void {
  describe('NotificationCenterViewModel', () => {
    it('category_changes_do_not_discard_current_account_unread_success_or_failure', 0, async (): Promise<void> => {
      const repository: NotificationTestRepository = new NotificationTestRepository();
      const model: NotificationCenterViewModel = new NotificationCenterViewModel(repository);
      repository.unread.enqueue(Result.ok<NotificationUnreadCounts>(new NotificationUnreadCounts(9)));
      await model.refreshUnread();
      const failure = repository.unread.defer();
      const first: Promise<void> = model.refreshUnread();
      repository.pages.enqueue(notificationPage([]));
      await model.select(NotificationKind.LIKE);
      failure.finish(Result.fail<NotificationUnreadCounts>('offline'));
      await first;
      expect(model.unreadAvailable).assertFalse();
      expect(model.counts.total()).assertEqual(9);
      const success = repository.unread.defer();
      const second: Promise<void> = model.refreshUnread();
      repository.pages.enqueue(notificationPage([]));
      await model.select(NotificationKind.MENTION);
      success.finish(Result.ok<NotificationUnreadCounts>(new NotificationUnreadCounts(4)));
      await second;
      expect(model.unreadAvailable).assertTrue();
      expect(model.counts.total()).assertEqual(4);
    });

    it('distinguishes_unknown_unread_counts_from_confirmed_zero_and_ignores_late_counts', 0, async (): Promise<void> => {
      const repository: NotificationTestRepository = new NotificationTestRepository();
      const model: NotificationCenterViewModel = new NotificationCenterViewModel(repository);
      expect(model.unreadAvailable).assertFalse();
      repository.unread.enqueue(Result.ok<NotificationUnreadCounts>(new NotificationUnreadCounts()));
      await model.refreshUnread();
      expect(model.unreadAvailable).assertTrue();
      const old = repository.unread.defer();
      const stale: Promise<void> = model.refreshUnread();
      repository.unread.enqueue(Result.fail<NotificationUnreadCounts>('offline'));
      await model.refreshUnread();
      old.finish(Result.ok<NotificationUnreadCounts>(new NotificationUnreadCounts(9)));
      await stale;
      expect(model.unreadAvailable).assertFalse();
      expect(model.counts.total()).assertEqual(0);
      model.clear();
      expect(model.unreadAvailable).assertFalse();
    });

    it('activate_loads_content_and_unread_and_preserves_counts_on_failure', 0, async (): Promise<void> => {
      const repository: NotificationTestRepository = new NotificationTestRepository();
      const model: NotificationCenterViewModel = new NotificationCenterViewModel(repository);
      repository.pages.enqueue(notificationPage(['n1']));
      repository.unread.enqueue(Result.ok<NotificationUnreadCounts>(new NotificationUnreadCounts(1, 2, 3)));
      await model.activate('a');
      expect(model.state).assertEqual(LoadState.READY);
      expect(model.items[0].id).assertEqual('n1');
      expect(model.counts.total()).assertEqual(6);
      expect(model.unreadAvailable).assertTrue();
      expect(repository.unreadCalls).assertEqual(1);
      repository.unread.enqueue(Result.fail<NotificationUnreadCounts>('offline'));
      await model.refreshUnread();
      expect(model.counts.total()).assertEqual(6);
      expect(model.unreadAvailable).assertFalse();
    });

    it('empty_and_auth_failure_keep_distinct_states', 0, async (): Promise<void> => {
      const repository: NotificationTestRepository = new NotificationTestRepository();
      const model: NotificationCenterViewModel = new NotificationCenterViewModel(repository);
      repository.pages.enqueue(notificationPage([]));
      await model.load(false);
      expect(model.state).assertEqual(LoadState.EMPTY);
      repository.pages.enqueue(Result.fail<NotificationPageResult>('login', true, ApiFailureKind.AUTH_EXPIRED));
      await model.load(false);
      expect(model.state).assertEqual(LoadState.ERROR);
      expect(model.errorMessage).assertEqual('login');
      expect(model.failureKind).assertEqual(ApiFailureKind.AUTH_EXPIRED);
    });

    it('kind_switch_rejects_old_response_and_passes_selected_kind', 0, async (): Promise<void> => {
      const repository: NotificationTestRepository = new NotificationTestRepository();
      const model: NotificationCenterViewModel = new NotificationCenterViewModel(repository);
      const old: TestPendingResult<NotificationPageResult> = repository.pages.defer();
      const loading: Promise<void> = model.load(false);
      repository.pages.enqueue(notificationPage(['like']));
      await model.select(NotificationKind.LIKE);
      old.finish(notificationPage(['comment']));
      await loading;
      expect(model.items[0].id).assertEqual('like');
      expect(model.kind).assertEqual(NotificationKind.LIKE);
      expect(repository.calls[1].kind).assertEqual(NotificationKind.LIKE);
      await model.select(NotificationKind.LIKE);
      expect(repository.calls.length).assertEqual(2);
    });

    it('account_change_rejects_both_old_list_and_unread_responses', 0, async (): Promise<void> => {
      const repository: NotificationTestRepository = new NotificationTestRepository();
      const model: NotificationCenterViewModel = new NotificationCenterViewModel(repository);
      const oldPage: TestPendingResult<NotificationPageResult> = repository.pages.defer();
      const oldCounts: TestPendingResult<NotificationUnreadCounts> = repository.unread.defer();
      const loading: Promise<void> = model.activate('a');
      repository.pages.enqueue(notificationPage(['b']));
      repository.unread.enqueue(Result.ok<NotificationUnreadCounts>(new NotificationUnreadCounts(2)));
      await model.activate('b');
      oldPage.finish(notificationPage(['a']));
      oldCounts.finish(Result.ok<NotificationUnreadCounts>(new NotificationUnreadCounts(99)));
      await loading;
      expect(model.items[0].id).assertEqual('b');
      expect(model.counts.total()).assertEqual(2);
      model.clear();
      expect(model.items.length).assertEqual(0);
      expect(model.counts.total()).assertEqual(0);
      expect(model.state).assertEqual(LoadState.IDLE);
    });

    it('pagination_retries_same_page_and_cursor_and_merges_unique_ids', 0, async (): Promise<void> => {
      const repository: NotificationTestRepository = new NotificationTestRepository();
      const model: NotificationCenterViewModel = new NotificationCenterViewModel(repository);
      repository.pages.enqueue(notificationPage(['n1'], 3, true, 'cursor'));
      await model.load(false);
      const page: TestPendingResult<NotificationPageResult> = repository.pages.defer();
      const loading: Promise<void> = model.loadMore();
      await model.loadMore();
      expect(repository.calls.length).assertEqual(2);
      page.finish(Result.fail<NotificationPageResult>('offline'));
      await loading;
      expect(model.items[0].id).assertEqual('n1');
      expect(model.state).assertEqual(LoadState.READY);
      expect(model.loadMoreFailed).assertTrue();
      expect(model.loadMoreErrorMessage).assertEqual('offline');
      repository.pages.enqueue(notificationPage(['n1', 'n2']));
      await model.loadMore();
      expect(repository.calls[1].page).assertEqual(3);
      expect(repository.calls[2].page).assertEqual(3);
      expect(repository.calls[2].cursor).assertEqual('cursor');
      expect(model.items.map((item: WeiboNotification): string => item.id).join(',')).assertEqual('n1,n2');
      expect(model.loadMoreFailed).assertFalse();
      expect(model.loadingMore).assertFalse();
      await model.loadMore();
      expect(repository.calls.length).assertEqual(3);
    });

    it('refresh_rejects_old_page_and_failure_keeps_existing_content', 0, async (): Promise<void> => {
      const repository: NotificationTestRepository = new NotificationTestRepository();
      const model: NotificationCenterViewModel = new NotificationCenterViewModel(repository);
      repository.pages.enqueue(notificationPage(['n1'], 2, true));
      await model.load(false);
      const old: TestPendingResult<NotificationPageResult> = repository.pages.defer();
      const loading: Promise<void> = model.loadMore();
      repository.pages.enqueue(notificationPage(['fresh']));
      repository.unread.enqueue(Result.ok<NotificationUnreadCounts>(new NotificationUnreadCounts()));
      await model.refresh();
      old.finish(notificationPage(['old']));
      await loading;
      expect(model.items[0].id).assertEqual('fresh');
      repository.pages.enqueue(Result.fail<NotificationPageResult>('offline'));
      repository.unread.enqueue(Result.fail<NotificationUnreadCounts>('offline'));
      await model.refresh();
      expect(model.items[0].id).assertEqual('fresh');
      expect(model.state).assertEqual(LoadState.ERROR);
      expect(model.refreshing).assertFalse();
    });

    it('clear_rejects_pending_unread_and_pagination_failure', 0, async (): Promise<void> => {
      const repository: NotificationTestRepository = new NotificationTestRepository();
      const model: NotificationCenterViewModel = new NotificationCenterViewModel(repository);
      repository.pages.enqueue(notificationPage(['n1'], 2, true));
      await model.load(false);
      const oldPage: TestPendingResult<NotificationPageResult> = repository.pages.defer();
      const oldCounts: TestPendingResult<NotificationUnreadCounts> = repository.unread.defer();
      const loading: Promise<void> = model.loadMore();
      const counting: Promise<void> = model.refreshUnread();
      model.clear();
      oldPage.finish(Result.fail<NotificationPageResult>('old failure'));
      oldCounts.finish(Result.ok<NotificationUnreadCounts>(new NotificationUnreadCounts(9)));
      await Promise.all([loading, counting]);
      expect(model.state).assertEqual(LoadState.IDLE);
      expect(model.counts.total()).assertEqual(0);
      expect(model.loadMoreFailed).assertFalse();
      expect(model.loadingMore).assertFalse();
    });
  });
}
