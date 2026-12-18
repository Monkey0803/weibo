import { describe, expect, it } from '@ohos/hypium';
import { DirectMessage, DirectMessagePage } from '../../../main/ets/model/DirectMessageModels';
import { ApiFailureKind, LoadState, Result } from '../../../main/ets/model/WeiboModels';
import { DirectMessageThreadRepository, DirectMessageThreadViewModel } from '../../../main/ets/viewmodel/DirectMessageThreadViewModel';
import { TestPendingResult, TestResultQueue } from './TestResultQueue';

class ThreadTestCall {
  readonly peer: string;
  readonly account: string;
  readonly value: string;
  constructor(peer: string, account: string, value: string) {
    this.peer = peer;
    this.account = account;
    this.value = value;
  }
}

class ThreadTestRepository implements DirectMessageThreadRepository {
  readonly reads: ThreadTestCall[] = [];
  readonly writes: ThreadTestCall[] = [];
  readonly pages: TestResultQueue<DirectMessagePage> = new TestResultQueue<DirectMessagePage>();
  readonly sends: TestResultQueue<DirectMessage> = new TestResultQueue<DirectMessage>();
  async directMessages(peer: string, account: string, cursor: string = ''): Promise<Result<DirectMessagePage>> {
    this.reads.push(new ThreadTestCall(peer, account, cursor));
    return await this.pages.next();
  }
  async sendDirectMessage(peer: string, account: string, text: string): Promise<Result<DirectMessage>> {
    this.writes.push(new ThreadTestCall(peer, account, text));
    return await this.sends.next();
  }
}

function threadMessage(id: string): DirectMessage {
  const item: DirectMessage = new DirectMessage();
  item.id = id;
  return item;
}

function threadPage(ids: string[], cursor: string = '', more: boolean = false): Result<DirectMessagePage> {
  return Result.ok<DirectMessagePage>(new DirectMessagePage(ids.map(threadMessage), cursor, more));
}

export default function directMessageThreadViewModelTest(): void {
  describe('DirectMessageThreadViewModel', () => {
    it('anchors_unread_at_incoming_messages_and_clamps_to_loaded_page', 0, (): void => {
      const vm = new DirectMessageThreadViewModel(new ThreadTestRepository());
      vm.items = [threadMessage('a'), threadMessage('b'), threadMessage('c'), threadMessage('d')];
      vm.items[1].outgoing = true;
      expect(vm.firstUnread(0)).assertEqual(-1);
      expect(vm.firstUnread(2)).assertEqual(2);
      expect(vm.firstUnread(3)).assertEqual(0);
      expect(vm.firstUnread(90)).assertEqual(0);
    });
    it('refresh_latest_keeps_history_cursor_and_deduplicates', 0, async (): Promise<void> => {
      const repo: ThreadTestRepository = new ThreadTestRepository(); const model: DirectMessageThreadViewModel = new DirectMessageThreadViewModel(repo);
      repo.pages.enqueue(threadPage(['10','20'], 'older', true)); await model.load('peer','a'); model.draft = 'keep';
      repo.pages.enqueue(threadPage(['20','30'])); expect(await model.refreshLatest()).assertTrue();
      expect(model.items.map((item: DirectMessage): string => item.id).join(',')).assertEqual('10,20,30');
      expect(model.draft).assertEqual('keep'); repo.pages.enqueue(threadPage(['5'])); await model.loadOlder();
      expect(repo.reads[2].value).assertEqual('older');
    });
    it('refresh_latest_backfills_until_overlap_instead_of_losing_messages', 0, async (): Promise<void> => {
      const repo: ThreadTestRepository = new ThreadTestRepository(); const model: DirectMessageThreadViewModel = new DirectMessageThreadViewModel(repo);
      repo.pages.enqueue(threadPage(['10'])); await model.load('peer','a');
      repo.pages.enqueue(threadPage(['40','50'], 'before40', true)); repo.pages.enqueue(threadPage(['10','20','30'], 'before10', true));
      expect(await model.refreshLatest()).assertTrue();
      expect(repo.reads[2].value).assertEqual('before40');
      expect(model.items.map((item: DirectMessage): string => item.id).join(',')).assertEqual('10,20,30,40,50');
    });
    it('refresh_latest_stops_on_unfilled_gap_without_partial_append', 0, async (): Promise<void> => {
      const repo: ThreadTestRepository = new ThreadTestRepository(); const model: DirectMessageThreadViewModel = new DirectMessageThreadViewModel(repo);
      repo.pages.enqueue(threadPage(['1'])); await model.load('peer','a');
      for (let index: number = 0; index < 5; index++) { repo.pages.enqueue(threadPage(['100' + index], 'c' + index, true)); }
      expect(await model.refreshLatest()).assertFalse(); expect(model.latestGap).assertTrue(); expect(model.items.length).assertEqual(1);
      expect(repo.reads.length).assertEqual(6);
    });
    it('refresh_failure_preserves_content_and_clear_rejects_late_response', 0, async (): Promise<void> => {
      const repo: ThreadTestRepository = new ThreadTestRepository(); const model: DirectMessageThreadViewModel = new DirectMessageThreadViewModel(repo);
      repo.pages.enqueue(threadPage(['1'])); await model.load('peer','a');
      repo.pages.enqueue(Result.fail<DirectMessagePage>('limited', false, ApiFailureKind.RATE_LIMITED));
      expect(await model.refreshLatest()).assertFalse(); expect(model.items.length).assertEqual(1); expect(model.latestError).assertEqual('limited');
      const deferred: TestPendingResult<DirectMessagePage> = repo.pages.defer(); const pending: Promise<boolean> = model.refreshLatest();
      model.draft = 'private'; model.clear(); deferred.finish(threadPage(['2'])); await pending;
      expect(model.items.length).assertEqual(0); expect(model.draft).assertEqual(''); expect(model.canSend()).assertFalse();
    });
    it('concurrent_send_and_refresh_keep_large_ids_in_order', 0, async (): Promise<void> => {
      const repo: ThreadTestRepository = new ThreadTestRepository(); const model: DirectMessageThreadViewModel = new DirectMessageThreadViewModel(repo);
      repo.pages.enqueue(threadPage(['90071992547409930'])); await model.load('peer','a');
      const deferred: TestPendingResult<DirectMessagePage> = repo.pages.defer(); const refresh: Promise<boolean> = model.refreshLatest();
      model.draft = 'send'; repo.sends.enqueue(Result.ok<DirectMessage>(threadMessage('90071992547409932'))); await model.send();
      deferred.finish(threadPage(['90071992547409931'])); await refresh;
      expect(model.items.map((item: DirectMessage): string => item.id).join(',')).assertEqual('90071992547409930,90071992547409931,90071992547409932');
    });
    it('cancel_latest_releases_refresh_and_ignores_hidden_response', 0, async (): Promise<void> => {
      const repo: ThreadTestRepository = new ThreadTestRepository(); const model: DirectMessageThreadViewModel = new DirectMessageThreadViewModel(repo);
      repo.pages.enqueue(threadPage(['1'])); await model.load('peer','a');
      const deferred: TestPendingResult<DirectMessagePage> = repo.pages.defer(); const refresh: Promise<boolean> = model.refreshLatest();
      expect(await model.refreshLatest()).assertFalse(); expect(repo.reads.length).assertEqual(2);
      model.cancelLatest(); deferred.finish(threadPage(['2'])); await refresh;
      expect(model.items.length).assertEqual(1); expect(model.refreshingLatest).assertFalse();
    });
    it('distinguishes_empty_and_initial_failure', 0, async (): Promise<void> => {
      const repository: ThreadTestRepository = new ThreadTestRepository();
      const model: DirectMessageThreadViewModel = new DirectMessageThreadViewModel(repository);
      repository.pages.enqueue(threadPage([]));
      await model.load('peer', 'a');
      expect(model.state).assertEqual(LoadState.EMPTY);
      repository.pages.enqueue(Result.fail<DirectMessagePage>('login', true, ApiFailureKind.AUTH_EXPIRED));
      await model.load('peer', 'a');
      expect(model.state).assertEqual(LoadState.ERROR);
      expect(model.failureKind).assertEqual(ApiFailureKind.AUTH_EXPIRED);
    });

    it('rejects_previous_peer_and_account_responses', 0, async (): Promise<void> => {
      const repository: ThreadTestRepository = new ThreadTestRepository();
      const model: DirectMessageThreadViewModel = new DirectMessageThreadViewModel(repository);
      const old: TestPendingResult<DirectMessagePage> = repository.pages.defer();
      const loading: Promise<void> = model.load('old-peer', 'a');
      repository.pages.enqueue(threadPage(['fresh']));
      await model.load('new-peer', 'b');
      old.finish(threadPage(['old']));
      await loading;
      expect(model.items[0].id).assertEqual('fresh');
      expect(repository.reads[1].peer).assertEqual('new-peer');
      expect(repository.reads[1].account).assertEqual('b');
    });

    it('retries_older_cursor_preserving_content_and_prepends_unique_messages', 0, async (): Promise<void> => {
      const repository: ThreadTestRepository = new ThreadTestRepository();
      const model: DirectMessageThreadViewModel = new DirectMessageThreadViewModel(repository);
      repository.pages.enqueue(threadPage(['m2', 'm3'], 'older', true));
      await model.load('peer', 'a');
      const page: TestPendingResult<DirectMessagePage> = repository.pages.defer();
      const loading: Promise<void> = model.loadOlder();
      await model.loadOlder();
      expect(repository.reads.length).assertEqual(2);
      page.finish(Result.fail<DirectMessagePage>('offline'));
      await loading;
      expect(model.items.length).assertEqual(2);
      expect(model.olderFailed).assertTrue();
      expect(model.errorMessage).assertEqual('offline');
      expect(model.loadingOlder).assertFalse();
      repository.pages.enqueue(threadPage(['m1', 'm2']));
      await model.loadOlder();
      expect(repository.reads[2].value).assertEqual('older');
      expect(model.items.map((item: DirectMessage): string => item.id).join(',')).assertEqual('m1,m2,m3');
      expect(model.errorMessage).assertEqual('');
      expect(model.hasOlder).assertFalse();
    });

    it('reload_releases_old_history_loading_and_allows_new_pagination', 0, async (): Promise<void> => {
      const repository: ThreadTestRepository = new ThreadTestRepository();
      const model: DirectMessageThreadViewModel = new DirectMessageThreadViewModel(repository);
      repository.pages.enqueue(threadPage(['old-first'], 'old-cursor', true));
      await model.load('peer', 'a');
      const old: TestPendingResult<DirectMessagePage> = repository.pages.defer();
      const loading: Promise<void> = model.loadOlder();
      repository.pages.enqueue(threadPage(['new-first'], 'new-cursor', true));
      await model.load('peer', 'b');
      old.finish(threadPage(['old-history']));
      await loading;
      expect(model.loadingOlder).assertFalse();
      repository.pages.enqueue(threadPage(['new-history']));
      await model.loadOlder();
      expect(repository.reads[3].account).assertEqual('b');
      expect(repository.reads[3].value).assertEqual('new-cursor');
      expect(model.items[0].id).assertEqual('new-history');
      expect(model.items[1].id).assertEqual('new-first');
    });

    it('failed_send_preserves_draft_and_success_appends_once', 0, async (): Promise<void> => {
      const repository: ThreadTestRepository = new ThreadTestRepository();
      const model: DirectMessageThreadViewModel = new DirectMessageThreadViewModel(repository);
      repository.pages.enqueue(threadPage(['m1']));
      await model.load('peer', 'a');
      model.draft = '  hello  ';
      repository.sends.enqueue(Result.fail<DirectMessage>('rejected', false, ApiFailureKind.API_REJECTED));
      const failure: Result<DirectMessage> = await model.send();
      expect(failure.success).assertFalse();
      expect(model.draft).assertEqual('  hello  ');
      expect(model.items.length).assertEqual(1);
      expect(model.sending).assertFalse();
      expect(model.errorMessage).assertEqual('rejected');
      expect(repository.writes.length).assertEqual(1);
      repository.sends.enqueue(Result.ok<DirectMessage>(threadMessage('m2')));
      await model.send();
      expect(repository.writes[1].peer).assertEqual('peer');
      expect(repository.writes[1].account).assertEqual('a');
      expect(repository.writes[1].value).assertEqual('hello');
      expect(model.items.map((item: DirectMessage): string => item.id).join(',')).assertEqual('m1,m2');
      expect(model.draft).assertEqual('');
      expect(model.state).assertEqual(LoadState.READY);
    });

    it('blocks_empty_and_concurrent_sends_without_retrying_unknown_results', 0, async (): Promise<void> => {
      const repository: ThreadTestRepository = new ThreadTestRepository();
      const model: DirectMessageThreadViewModel = new DirectMessageThreadViewModel(repository);
      await model.send();
      expect(repository.writes.length).assertEqual(0);
      repository.pages.enqueue(threadPage([]));
      await model.load('peer', 'a');
      model.draft = 'hello';
      const pending: TestPendingResult<DirectMessage> = repository.sends.defer();
      const sending: Promise<Result<DirectMessage>> = model.send();
      const duplicate: Result<DirectMessage> = await model.send();
      expect(duplicate.success).assertFalse();
      expect(repository.writes.length).assertEqual(1);
      pending.finish(Result.fail<DirectMessage>('unknown', false, ApiFailureKind.RESULT_UNKNOWN));
      await sending;
      expect(repository.writes.length).assertEqual(1);
      expect(model.draft).assertEqual('hello');
    });

    it('invalidate_rejects_late_send_after_account_reload', 0, async (): Promise<void> => {
      const repository: ThreadTestRepository = new ThreadTestRepository();
      const model: DirectMessageThreadViewModel = new DirectMessageThreadViewModel(repository);
      repository.pages.enqueue(threadPage(['a-message']));
      await model.load('peer', 'a');
      model.draft = 'old draft';
      const pending: TestPendingResult<DirectMessage> = repository.sends.defer();
      const sending: Promise<Result<DirectMessage>> = model.send();
      model.invalidate();
      repository.pages.enqueue(threadPage(['b-message']));
      await model.load('peer', 'b');
      model.draft = 'new draft';
      pending.finish(Result.ok<DirectMessage>(threadMessage('old-send')));
      const result: Result<DirectMessage> = await sending;
      expect(result.success).assertFalse();
      expect(model.items[0].id).assertEqual('b-message');
      expect(model.draft).assertEqual('new draft');
      expect(model.sending).assertFalse();
    });

    it('invalidate_rejects_pending_history', 0, async (): Promise<void> => {
      const repository: ThreadTestRepository = new ThreadTestRepository();
      const model: DirectMessageThreadViewModel = new DirectMessageThreadViewModel(repository);
      repository.pages.enqueue(threadPage(['current'], 'older', true));
      await model.load('peer', 'a');
      const old: TestPendingResult<DirectMessagePage> = repository.pages.defer();
      const loading: Promise<void> = model.loadOlder();
      model.invalidate();
      old.finish(threadPage(['old']));
      await loading;
      expect(model.items[0].id).assertEqual('current');
      expect(model.loadingOlder).assertFalse();
    });
  });
}
