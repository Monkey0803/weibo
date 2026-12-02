import { describe, expect, it } from '@ohos/hypium';
import { common } from '@kit.AbilityKit';
import { abilityDelegatorRegistry } from '@kit.TestKit';
import { AccountManager, AccountSessionAccess } from '../../../main/ets/service/AccountManager';
import { WeiboSession } from '../../../main/ets/service/WeiboSession';
import { WeiboHttpClient } from '../../../main/ets/service/WeiboHttpClient';
import { SecureAccountVault } from '../../../main/ets/service/SecureAccountVault';
import { AccountCookieRecord, AccountVaultPayload, StoredAccountRecord } from '../../../main/ets/model/AccountModels';
import { AuthSessionRepository, AuthViewModel } from '../../../main/ets/viewmodel/AuthViewModel';
import { ApiFailureKind, LoadState, Result, SessionInfo } from '../../../main/ets/model/WeiboModels';

class SafetyCookieAccess extends AccountSessionAccess {
  clearSucceeds: boolean = true;
  restores: number = 0;
  snapshotAccount: string = 'A';
  snapshotCalls: number = 0;

  async clear(): Promise<boolean> { return this.clearSucceeds; }
  async restore(_cookies: AccountCookieRecord[]): Promise<void> { this.restores++; }
  async cookies(): Promise<AccountCookieRecord[]> {
    this.snapshotCalls++;
    return [new AccountCookieRecord('SUB', this.snapshotAccount, '.weibo.cn', '/', '', true, true, true)];
  }
}

class SafetyBlockingRestore extends SafetyCookieAccess {
  private complete: () => void = (): void => {};
  readonly pending: Promise<void>;
  constructor() {
    super();
    this.pending = new Promise<void>((resolve): void => { this.complete = resolve; });
  }
  async restore(_cookies: AccountCookieRecord[]): Promise<void> { await this.pending; }
  finish(): void { this.complete(); }
}

class SafetyAccountVault extends SecureAccountVault {
  saved: AccountVaultPayload = new AccountVaultPayload();
  async initialize(_context: common.Context): Promise<void> {}
  async load(): Promise<AccountVaultPayload> {
    return new AccountVaultPayload([
      new StoredAccountRecord('A', [], 1), new StoredAccountRecord('B', [], 1)
    ], 'A');
  }
  async save(payload: AccountVaultPayload): Promise<void> { this.saved = payload; }
}

class SafetySessionProbe implements AuthSessionRepository {
  calls: number = 0;
  private complete: (result: Result<SessionInfo>) => void = (_result: Result<SessionInfo>): void => {};
  readonly pending: Promise<Result<SessionInfo>>;
  constructor() {
    this.pending = new Promise<Result<SessionInfo>>((resolve): void => { this.complete = resolve; });
  }
  async session(): Promise<Result<SessionInfo>> { this.calls++; return this.pending; }
  finish(result: Result<SessionInfo>): void { this.complete(result); }
}

async function safetyManager(cookies: SafetyCookieAccess, vault: SafetyAccountVault): Promise<AccountManager> {
  const manager: AccountManager = new AccountManager(cookies, vault);
  await manager.initialize(abilityDelegatorRegistry.getAbilityDelegator().getAppContext());
  return manager;
}

export default function accountSafetyTest(): void {
  describe('AccountSafety', (): void => {
    it('failed_cookie_clear_preserves_identity_and_does_not_restore_another_account', 0, async (): Promise<void> => {
      const cookies: SafetyCookieAccess = new SafetyCookieAccess();
      const manager: AccountManager = await safetyManager(cookies, new SafetyAccountVault());
      cookies.clearSucceeds = false;
      expect(await manager.activate('B')).assertFalse();
      expect(manager.activeUserId).assertEqual('A');
      expect(cookies.restores).assertEqual(0);
    });
    it('failed_cookie_clear_does_not_enter_add_mode_or_remove_the_active_record', 0, async (): Promise<void> => {
      const cookies: SafetyCookieAccess = new SafetyCookieAccess();
      const manager: AccountManager = await safetyManager(cookies, new SafetyAccountVault());
      cookies.clearSucceeds = false;
      expect(await manager.beginAdd()).assertFalse();
      expect(manager.addingAccount).assertFalse();
      expect(await manager.remove('A')).assertFalse();
      expect(await manager.logoutActive()).assertFalse();
      expect(manager.activeUserId).assertEqual('A');
      expect(manager.accounts.length).assertEqual(2);
    });
    it('session_probe_and_cookie_capture_are_atomic_against_account_switch', 0, async (): Promise<void> => {
      const cookies: SafetyCookieAccess = new SafetyCookieAccess();
      const vault: SafetyAccountVault = new SafetyAccountVault();
      const manager: AccountManager = await safetyManager(cookies, vault);
      const probe: SafetySessionProbe = new SafetySessionProbe();
      const inspecting: Promise<Result<SessionInfo>> = manager.inspectSession(
        (): Promise<Result<SessionInfo>> => probe.session(), (): boolean => true);
      const switching: Promise<boolean> = manager.activate('B');
      await Promise.resolve();
      expect(cookies.restores).assertEqual(0);
      probe.finish(Result.ok<SessionInfo>(new SessionInfo(true, 'A')));
      await inspecting;
      expect(await switching).assertTrue();
      expect(manager.activeUserId).assertEqual('B');
      expect(vault.saved.accounts[0].cookies[0].value).assertEqual('A');
    });
    it('a_stale_probe_cannot_restore_login_or_capture_cookies_after_logout_requested', 0, async (): Promise<void> => {
      const cookies: SafetyCookieAccess = new SafetyCookieAccess();
      const manager: AccountManager = await safetyManager(cookies, new SafetyAccountVault());
      const probe: SafetySessionProbe = new SafetySessionProbe();
      const auth: AuthViewModel = new AuthViewModel(manager, probe);
      const refresh: Promise<void> = auth.refresh();
      await Promise.resolve();
      const logout: Promise<boolean> = auth.logout();
      probe.finish(Result.ok<SessionInfo>(new SessionInfo(true, 'A')));
      await refresh;
      expect(await logout).assertTrue();
      expect(auth.loggedIn).assertFalse();
      expect(auth.userId).assertEqual('');
      expect(cookies.snapshotCalls).assertEqual(0);
    });
    it('failed_add_and_remove_preserve_the_displayed_login_identity', 0, async (): Promise<void> => {
      const cookies: SafetyCookieAccess = new SafetyCookieAccess();
      const manager: AccountManager = await safetyManager(cookies, new SafetyAccountVault());
      const auth: AuthViewModel = new AuthViewModel(manager, new SafetySessionProbe());
      auth.loggedIn = true;
      auth.userId = 'A';
      cookies.clearSucceeds = false;
      expect(await auth.beginAddAccount()).assertFalse();
      expect(await auth.removeAccount('A')).assertFalse();
      expect(auth.loggedIn).assertTrue();
      expect(auth.userId).assertEqual('A');
    });
    it('authentication_expiry_clears_identity_and_concurrent_transitions_are_rejected', 0, async (): Promise<void> => {
      const manager: AccountManager = await safetyManager(new SafetyCookieAccess(), new SafetyAccountVault());
      const probe: SafetySessionProbe = new SafetySessionProbe();
      const auth: AuthViewModel = new AuthViewModel(manager, probe);
      auth.loggedIn = true;
      auth.userId = 'A';
      probe.finish(Result.fail<SessionInfo>('', true, ApiFailureKind.AUTH_EXPIRED));
      await auth.refresh();
      expect(auth.loggedIn).assertFalse();
      expect(auth.userId).assertEqual('');
      const logout: Promise<boolean> = auth.logout();
      expect(await auth.switchAccount('B')).assertFalse();
      expect(await logout).assertTrue();
    });
    it('failed_transition_does_not_leave_an_invalidated_probe_loading_forever', 0, async (): Promise<void> => {
      const cookies: SafetyCookieAccess = new SafetyCookieAccess();
      const manager: AccountManager = await safetyManager(cookies, new SafetyAccountVault());
      const probe: SafetySessionProbe = new SafetySessionProbe();
      const auth: AuthViewModel = new AuthViewModel(manager, probe);
      auth.loggedIn = true;
      auth.userId = 'A';
      const refresh: Promise<void> = auth.refresh();
      await Promise.resolve();
      cookies.clearSucceeds = false;
      const logout: Promise<boolean> = auth.logout();
      probe.finish(Result.ok<SessionInfo>(new SessionInfo(true, 'A')));
      await refresh;
      expect(await logout).assertFalse();
      expect(auth.state).assertEqual(LoadState.READY);
      expect(auth.loggedIn).assertTrue();
    });
    it('authenticated_writes_are_blocked_until_account_cookie_restoration_finishes', 0, async (): Promise<void> => {
      const cookies: SafetyBlockingRestore = new SafetyBlockingRestore();
      const manager: AccountManager = await safetyManager(cookies, new SafetyAccountVault());
      const switching: Promise<boolean> = manager.activate('B');
      await Promise.resolve();
      const result: Result<string> = await new WeiboHttpClient().post('https://m.weibo.cn/api/statuses/update', 'status=must-not-send');
      expect(result.authRequired).assertTrue();
      expect(WeiboSession.writesAllowed()).assertFalse();
      cookies.finish();
      expect(await switching).assertTrue();
      expect(WeiboSession.writesAllowed()).assertTrue();
    });
    it('cancel_add_keeps_recovery_state_when_restoring_previous_account_fails', 0, async (): Promise<void> => {
      const cookies: SafetyCookieAccess = new SafetyCookieAccess();
      const manager: AccountManager = await safetyManager(cookies, new SafetyAccountVault());
      expect(await manager.beginAdd()).assertTrue();
      cookies.clearSucceeds = false;
      expect(await manager.cancelAdd()).assertFalse();
      expect(manager.addingAccount).assertTrue();
      cookies.clearSucceeds = true;
      expect(await manager.cancelAdd()).assertTrue();
      expect(manager.activeUserId).assertEqual('A');
    });
  });
}
