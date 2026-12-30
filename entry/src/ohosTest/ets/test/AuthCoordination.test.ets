import { describe, expect, it } from '@ohos/hypium';
import { common } from '@kit.AbilityKit';
import { AccountManager } from '../../../main/ets/service/AccountManager';
import { VideoProgressService } from '../../../main/ets/service/VideoProgressService';
import { AccountSummary } from '../../../main/ets/model/AccountModels';
import { ApiFailureKind, LoadState, Result, SessionInfo } from '../../../main/ets/model/WeiboModels';
import { AuthSessionRepository, AuthViewModel } from '../../../main/ets/viewmodel/AuthViewModel';
import { AccountContentTarget, AccountInboxTarget, AccountNotificationTarget, AccountProgressTarget,
  AccountSearchTarget, AuthAccountCoordinator } from '../../../main/ets/viewmodel/AuthAccountCoordinator';
import { TestPendingResult, TestResultQueue } from './TestResultQueue';

class CoordinationTargets implements AccountContentTarget, AccountInboxTarget, AccountNotificationTarget,
  AccountProgressTarget, AccountSearchTarget {
  readonly events: string[];
  readonly name: string;
  unread: TestPendingResult<boolean> | undefined = undefined;
  readonly unreadStarted: TestPendingResult<boolean> = new TestPendingResult<boolean>();
  constructor(name: string, events: string[]) { this.name = name; this.events = events; }
  setAccount(id: string): void { this.events.push(this.name + ':account:' + id); }
  invalidate(): void { this.events.push(this.name + ':invalidate'); }
  invalidateWriter(): void { this.events.push(this.name + ':invalidateWriter'); }
  clear(id: string = ''): void { this.events.push(this.name + ':clear:' + id); }
  async refreshUnread(): Promise<void> {
    this.events.push(this.name + ':unread'); this.unreadStarted.finish(Result.ok<boolean>(true)); if (this.unread !== undefined) { await this.unread.response; }
  }
}
class CoordinationManager extends AccountManager {
  readonly activations: string[] = [];
  readonly removals: string[] = [];
  activateResult: boolean = true;
  changeResult: boolean = true;
  activatePending: TestPendingResult<boolean> | undefined = undefined;
  async initialize(_context: common.Context): Promise<void> {}
  async inspectSession(probe: () => Promise<Result<SessionInfo>>, _current: () => boolean): Promise<Result<SessionInfo>> { return probe(); }
  async activate(id: string): Promise<boolean> {
    this.activations.push(id);
    const result: boolean = this.activatePending === undefined ? this.activateResult : (await this.activatePending.response).data === true;
    if (result) { this.activeUserId = id; }
    return result;
  }
  async logoutActive(): Promise<boolean> { if (this.changeResult) { this.activeUserId = ''; } return this.changeResult; }
  async beginAdd(): Promise<boolean> { if (this.changeResult) { this.addingAccount = true; this.activeUserId = ''; } return this.changeResult; }
  async cancelAdd(): Promise<boolean> { if (this.changeResult) { this.addingAccount = false; } return this.changeResult; }
  async remove(id: string): Promise<boolean> { this.removals.push(id); if (this.changeResult && this.activeUserId === id) { this.activeUserId = ''; } return this.changeResult; }
}
class CoordinationRepository implements AuthSessionRepository {
  readonly responses: TestResultQueue<SessionInfo> = new TestResultQueue<SessionInfo>();
  calls: number = 0;
  async session(): Promise<Result<SessionInfo>> { this.calls++; return this.responses.next(); }
}
class CoordinationFixture {
  readonly events: string[] = [];
  readonly manager: CoordinationManager = new CoordinationManager();
  readonly repository: CoordinationRepository = new CoordinationRepository();
  readonly progress: CoordinationTargets = new CoordinationTargets('progress', this.events);
  readonly feed: CoordinationTargets = new CoordinationTargets('feed', this.events);
  readonly search: CoordinationTargets = new CoordinationTargets('search', this.events);
  readonly notifications: CoordinationTargets = new CoordinationTargets('notifications', this.events);
  readonly messages: CoordinationTargets = new CoordinationTargets('messages', this.events);
  readonly coordinator: AuthAccountCoordinator = new AuthAccountCoordinator(this.progress, this.feed, this.search, this.notifications, this.messages);
  readonly auth: AuthViewModel = new AuthViewModel(this.manager, this.repository, new VideoProgressService(), this.coordinator);
  login(id: string): void { this.auth.loggedIn = true; this.auth.userId = id; this.manager.activeUserId = id; }
}
function coordinationSession(id: string): Result<SessionInfo> { return Result.ok<SessionInfo>(new SessionInfo(id.length > 0, id)); }

export default function authCoordinationTest(): void {
  describe('AuthCoordination', (): void => {
    it('coordinator_keeps_transition_and_identity_delivery_order', 0, (): void => {
      const f: CoordinationFixture = new CoordinationFixture();
      f.coordinator.invalidate(); f.coordinator.setProgressAccount('A'); f.coordinator.setContentAccount('A'); f.coordinator.clearInbox('A');
      expect(f.events.join(',')).assertEqual('search:invalidate,progress:invalidateWriter,progress:account:A,feed:account:A,search:account:A,notifications:clear:A,messages:clear:A');
    });
    it('successful_login_copies_accounts_and_refreshes_unread_after_identity_delivery', 0, async (): Promise<void> => {
      const f: CoordinationFixture = new CoordinationFixture();
      f.manager.accounts = [new AccountSummary('A', true)]; f.repository.responses.enqueue(coordinationSession('A'));
      await f.auth.refresh();
      expect(f.auth.loggedIn).assertTrue(); expect(f.auth.userId).assertEqual('A'); expect(f.auth.state).assertEqual(LoadState.READY);
      expect(f.auth.accounts === f.manager.accounts).assertFalse(); expect(f.auth.accounts.length).assertEqual(1);
      expect(f.events.join(',')).assertEqual('progress:account:A,feed:account:A,search:account:A,notifications:clear:A,messages:clear:A,notifications:unread');
    });
    it('guest_refresh_clears_scopes_without_fetching_unread', 0, async (): Promise<void> => {
      const f: CoordinationFixture = new CoordinationFixture(); f.login('A'); f.repository.responses.enqueue(coordinationSession(''));
      await f.auth.refresh(); expect(f.auth.loggedIn).assertFalse(); expect(f.events.includes('notifications:unread')).assertFalse();
      expect(f.auth.startupLoggedIn).assertFalse();
      expect(f.events[f.events.length - 1]).assertEqual('messages:clear:');
    });
    it('latest_refresh_wins_and_late_identity_never_reaches_shared_targets', 0, async (): Promise<void> => {
      const f: CoordinationFixture = new CoordinationFixture(); const late = f.repository.responses.defer(); const first = f.auth.refresh();
      f.repository.responses.enqueue(coordinationSession('B')); await f.auth.refresh();
      late.finish(coordinationSession('A')); await first;
      expect(f.auth.userId).assertEqual('B'); expect(f.events.includes('feed:account:A')).assertFalse();
    });
    it('network_failure_preserves_identity_but_auth_expiry_invalidates_every_scope', 0, async (): Promise<void> => {
      const f: CoordinationFixture = new CoordinationFixture(); f.login('A');
      f.repository.responses.enqueue(Result.fail<SessionInfo>('offline', false, ApiFailureKind.NETWORK)); await f.auth.refresh();
      expect(f.auth.startupLoggedIn).assertFalse();
      expect(f.auth.userId).assertEqual('A'); expect(f.events.length).assertEqual(0); expect(f.auth.errorMessage).assertEqual('offline');
      f.repository.responses.enqueue(Result.fail<SessionInfo>('expired', true, ApiFailureKind.AUTH_EXPIRED)); await f.auth.refresh();
      expect(f.auth.userId).assertEqual(''); expect(f.auth.state).assertEqual(LoadState.ERROR);
      expect(f.events.join(',')).assertEqual('progress:account:,feed:account:,search:account:,notifications:clear:,messages:clear:');
    });
    it('logout_invalidates_pending_login_before_clearing_scopes', 0, async (): Promise<void> => {
      const f: CoordinationFixture = new CoordinationFixture(); const late = f.repository.responses.defer(); const refresh = f.auth.refresh();
      expect(f.auth.startupLoggedIn === undefined).assertTrue();
      expect(await f.auth.logout()).assertTrue(); late.finish(coordinationSession('A')); await refresh;
      expect(f.auth.startupLoggedIn).assertFalse();
      expect(f.auth.userId).assertEqual(''); expect(f.auth.state).assertEqual(LoadState.READY);
      expect(f.events.slice(0, 2).join(',')).assertEqual('search:invalidate,progress:invalidateWriter');
      expect(f.events.includes('progress:account:A')).assertFalse();
    });
    it('switch_excludes_parallel_transitions_and_refresh_until_complete', 0, async (): Promise<void> => {
      const f: CoordinationFixture = new CoordinationFixture(); f.login('A'); const pending: TestPendingResult<boolean> = new TestPendingResult<boolean>();
      f.manager.activatePending = pending; f.repository.responses.enqueue(coordinationSession('B')); const switching = f.auth.switchAccount('B');
      expect(await f.auth.logout()).assertFalse(); expect(await f.auth.beginAddAccount()).assertFalse(); await f.auth.refresh();
      expect(f.repository.calls).assertEqual(0); pending.finish(Result.ok<boolean>(true)); expect(await switching).assertTrue();
      expect(f.auth.userId).assertEqual('B'); expect(f.manager.activations.join(',')).assertEqual('B');
    });
    it('switch_refresh_failure_rolls_back_and_redelivers_previous_identity', 0, async (): Promise<void> => {
      const f: CoordinationFixture = new CoordinationFixture(); f.login('A');
      f.repository.responses.enqueue(Result.fail<SessionInfo>('offline', false, ApiFailureKind.NETWORK)); f.repository.responses.enqueue(coordinationSession('A'));
      expect(await f.auth.switchAccount('B')).assertFalse(); expect(f.manager.activations.join(',')).assertEqual('B,A');
      expect(f.auth.userId).assertEqual('A'); expect(f.events[f.events.length - 1]).assertEqual('notifications:unread');
    });
    it('wrong_identity_after_switch_is_removed_and_never_left_displayed', 0, async (): Promise<void> => {
      const f: CoordinationFixture = new CoordinationFixture(); f.login('A'); f.repository.responses.enqueue(coordinationSession('C'));
      expect(await f.auth.switchAccount('B')).assertFalse(); expect(f.manager.removals.join(',')).assertEqual('B');
      expect(f.auth.userId).assertEqual(''); expect(f.events[f.events.length - 1]).assertEqual('messages:clear:');
    });
    it('failed_activation_only_clears_display_if_manager_lost_its_account', 0, async (): Promise<void> => {
      const f: CoordinationFixture = new CoordinationFixture(); f.login('A'); f.manager.activateResult = false;
      expect(await f.auth.switchAccount('B')).assertFalse(); expect(f.auth.userId).assertEqual('A');
      f.manager.activeUserId = ''; expect(await f.auth.switchAccount('B')).assertFalse(); expect(f.auth.userId).assertEqual('');
    });
    it('failed_add_remove_and_logout_keep_identity_and_unlock_transition', 0, async (): Promise<void> => {
      const f: CoordinationFixture = new CoordinationFixture(); f.login('A'); f.manager.changeResult = false;
      expect(await f.auth.beginAddAccount()).assertFalse(); expect(await f.auth.removeAccount('A')).assertFalse(); expect(await f.auth.logout()).assertFalse();
      expect(f.auth.userId).assertEqual('A'); f.manager.changeResult = true; expect(await f.auth.logout()).assertTrue();
    });
    it('add_cancel_remove_preserve_existing_refresh_and_clear_rules', 0, async (): Promise<void> => {
      const f: CoordinationFixture = new CoordinationFixture(); f.login('A'); expect(await f.auth.beginAddAccount()).assertTrue();
      expect(f.auth.addingAccount).assertTrue(); expect(f.auth.userId).assertEqual('');
      f.manager.activeUserId = 'A'; f.repository.responses.enqueue(coordinationSession('A')); await f.auth.cancelAddAccount();
      expect(f.auth.userId).assertEqual('A'); expect(f.auth.addingAccount).assertFalse();
      const count: number = f.events.length; expect(await f.auth.removeAccount('B')).assertTrue(); expect(f.auth.userId).assertEqual('A');
      expect(f.events.slice(count).join(',')).assertEqual('search:invalidate,progress:invalidateWriter');
      expect(await f.auth.removeAccount('A')).assertTrue(); expect(f.auth.userId).assertEqual('');
    });
    it('late_unread_completion_after_logout_cannot_restore_auth_identity', 0, async (): Promise<void> => {
      const f: CoordinationFixture = new CoordinationFixture(); f.notifications.unread = new TestPendingResult<boolean>();
      f.repository.responses.enqueue(coordinationSession('A')); const refresh = f.auth.refresh();
      await f.notifications.unreadStarted.response;
      expect(f.auth.startupLoggedIn).assertTrue();
      expect(await f.auth.logout()).assertTrue(); f.notifications.unread.finish(Result.ok<boolean>(true)); await refresh;
      expect(f.auth.userId).assertEqual(''); expect(f.auth.loggedIn).assertFalse();
    });
  });
}
