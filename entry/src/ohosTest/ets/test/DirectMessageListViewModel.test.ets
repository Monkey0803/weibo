import { describe, expect, it } from '@ohos/hypium';
import { DirectMessageConversation, DirectMessageConversationPage } from '../../../main/ets/model/DirectMessageModels';
import { ApiFailureKind, LoadState, Result } from '../../../main/ets/model/WeiboModels';
import { DirectMessageListRepository, DirectMessageListViewModel } from '../../../main/ets/viewmodel/DirectMessageListViewModel';
import { TestPendingResult, TestResultQueue } from './TestResultQueue';

class ConversationTestRepository implements DirectMessageListRepository {
  readonly cursors: string[] = [];
  readonly responses: TestResultQueue<DirectMessageConversationPage> = new TestResultQueue<DirectMessageConversationPage>();

  async directMessageConversations(cursor: string = ''): Promise<Result<DirectMessageConversationPage>> {
    this.cursors.push(cursor);
    return await this.responses.next();
  }
}

function conversationPage(ids: string[], cursor: string = '', more: boolean = false): Result<DirectMessageConversationPage> {
  const items: DirectMessageConversation[] = ids.map((id: string): DirectMessageConversation => {
    const item: DirectMessageConversation = new DirectMessageConversation();
    item.user.id = id;
    return item;
  });
  return Result.ok<DirectMessageConversationPage>(new DirectMessageConversationPage(items, cursor, more));
}

export default function directMessageListViewModelTest(): void {
  describe('DirectMessageListViewModel', () => {
    it('distinguishes_empty_and_initial_auth_failure', 0, async (): Promise<void> => {
      const repository: ConversationTestRepository = new ConversationTestRepository();
      const model: DirectMessageListViewModel = new DirectMessageListViewModel(repository);
      repository.responses.enqueue(conversationPage([]));
      await model.activate('a');
      expect(model.state).assertEqual(LoadState.EMPTY);
      repository.responses.enqueue(Result.fail<DirectMessageConversationPage>('login', true, ApiFailureKind.AUTH_EXPIRED));
      await model.refresh();
      expect(model.state).assertEqual(LoadState.ERROR);
      expect(model.errorMessage).assertEqual('login');
      expect(model.failureKind).assertEqual(ApiFailureKind.AUTH_EXPIRED);
      expect(model.refreshing).assertFalse();
    });

    it('retries_same_cursor_and_merges_by_user_without_parallel_pagination', 0, async (): Promise<void> => {
      const repository: ConversationTestRepository = new ConversationTestRepository();
      const model: DirectMessageListViewModel = new DirectMessageListViewModel(repository);
      repository.responses.enqueue(conversationPage(['u1'], 'cursor', true));
      await model.activate('a');
      const page: TestPendingResult<DirectMessageConversationPage> = repository.responses.defer();
      const loading: Promise<void> = model.loadMore();
      await model.loadMore();
      expect(repository.cursors.length).assertEqual(2);
      page.finish(Result.fail<DirectMessageConversationPage>('offline'));
      await loading;
      expect(model.items[0].user.id).assertEqual('u1');
      expect(model.loadMoreFailed).assertTrue();
      expect(model.loadingMore).assertFalse();
      repository.responses.enqueue(conversationPage(['u1', 'u2'], '', false));
      await model.loadMore();
      expect(repository.cursors.join(',')).assertEqual(',cursor,cursor');
      expect(model.items.map((item: DirectMessageConversation): string => item.user.id).join(',')).assertEqual('u1,u2');
      expect(model.loadMoreFailed).assertFalse();
      await model.loadMore();
      expect(repository.cursors.length).assertEqual(3);
    });

    it('latest_refresh_wins_over_an_older_initial_response', 0, async (): Promise<void> => {
      const repository: ConversationTestRepository = new ConversationTestRepository();
      const model: DirectMessageListViewModel = new DirectMessageListViewModel(repository);
      const old: TestPendingResult<DirectMessageConversationPage> = repository.responses.defer();
      const loading: Promise<void> = model.activate('a');
      repository.responses.enqueue(conversationPage(['fresh']));
      await model.refresh();
      old.finish(conversationPage(['old']));
      await loading;
      expect(model.items[0].user.id).assertEqual('fresh');
      expect(model.state).assertEqual(LoadState.READY);
    });

    it('account_change_rejects_previous_initial_response', 0, async (): Promise<void> => {
      const repository: ConversationTestRepository = new ConversationTestRepository();
      const model: DirectMessageListViewModel = new DirectMessageListViewModel(repository);
      const old: TestPendingResult<DirectMessageConversationPage> = repository.responses.defer();
      const loading: Promise<void> = model.activate('a');
      repository.responses.enqueue(conversationPage(['account-b']));
      await model.activate('b');
      old.finish(conversationPage(['account-a'], 'old', true));
      await loading;
      expect(model.items[0].user.id).assertEqual('account-b');
      expect(model.hasMore).assertFalse();
    });

    it('clear_rejects_pending_pagination_and_resets_account_state', 0, async (): Promise<void> => {
      const repository: ConversationTestRepository = new ConversationTestRepository();
      const model: DirectMessageListViewModel = new DirectMessageListViewModel(repository);
      repository.responses.enqueue(conversationPage(['u1'], 'cursor', true));
      await model.activate('a');
      const old: TestPendingResult<DirectMessageConversationPage> = repository.responses.defer();
      const loading: Promise<void> = model.loadMore();
      model.clear();
      old.finish(Result.fail<DirectMessageConversationPage>('old failure'));
      await loading;
      expect(model.items.length).assertEqual(0);
      expect(model.state).assertEqual(LoadState.IDLE);
      expect(model.errorMessage).assertEqual('');
      expect(model.loadingMore).assertFalse();
      expect(model.loadMoreFailed).assertFalse();
      expect(model.hasMore).assertFalse();
    });

    it('refresh_invalidates_old_page_and_refresh_failure_preserves_content', 0, async (): Promise<void> => {
      const repository: ConversationTestRepository = new ConversationTestRepository();
      const model: DirectMessageListViewModel = new DirectMessageListViewModel(repository);
      repository.responses.enqueue(conversationPage(['u1'], 'cursor', true));
      await model.activate('a');
      const old: TestPendingResult<DirectMessageConversationPage> = repository.responses.defer();
      const loading: Promise<void> = model.loadMore();
      repository.responses.enqueue(conversationPage(['fresh']));
      await model.refresh();
      old.finish(conversationPage(['old']));
      await loading;
      expect(model.items[0].user.id).assertEqual('fresh');
      repository.responses.enqueue(Result.fail<DirectMessageConversationPage>('offline'));
      await model.refresh();
      expect(model.items[0].user.id).assertEqual('fresh');
      expect(model.state).assertEqual(LoadState.ERROR);
      expect(model.refreshing).assertFalse();
    });
  });
}
