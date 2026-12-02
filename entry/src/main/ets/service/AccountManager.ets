import { previewImageCache } from './PreviewImageCache';
import { imageFileCache } from './ImageResources';
import { writeOperationGuard } from './WriteOperationGuard';
import { videoProgress } from './VideoProgressService';
import { common } from '@kit.AbilityKit';
import { webview } from '@kit.ArkWeb';
import { AccountCookieRecord, AccountSummary, AccountVaultPayload, StoredAccountRecord } from '../model/AccountModels';
import { AccountCookiePolicy } from './AccountCookiePolicy';
import { SecureAccountVault, secureAccountVault } from './SecureAccountVault';
import { SessionCookiePolicy } from './SessionCookiePolicy';
import { WeiboSession } from './WeiboSession';
import { Result, SessionInfo } from '../model/WeiboModels';
import { hilog } from '@kit.PerformanceAnalysisKit';

const ACCOUNT_DOMAIN: number = 0x0000;
const ACCOUNT_TAG: string = 'AccountManager';

/** ArkWeb 边界集中在这里，账号转换可用受控会话实现做回归验证。 */
export class AccountSessionAccess {
  async cookies(): Promise<AccountCookieRecord[]> {
    const source: webview.WebHttpCookie[] = await webview.WebCookieManager.fetchAllCookies(false);
    const cookies: AccountCookieRecord[] = [];
    source.forEach((cookie: webview.WebHttpCookie): void => {
      if (SessionCookiePolicy.isWeiboDomain(cookie.domain)) {
        cookies.push(new AccountCookieRecord(cookie.name, cookie.value, cookie.domain, cookie.path,
          cookie.expiresDate, cookie.isSessionCookie, cookie.isHttpOnly, cookie.isSecure));
      }
    });
    return cookies;
  }

  async clear(): Promise<boolean> {
    return WeiboSession.clear();
  }

  async restore(cookies: AccountCookieRecord[]): Promise<void> {
    cookies.forEach((cookie: AccountCookieRecord): void => {
      webview.WebCookieManager.configCookieSync(AccountCookiePolicy.restoreUrl(cookie),
        AccountCookiePolicy.restoreValue(cookie), false, true);
    });
    await webview.WebCookieManager.saveCookieAsync();
    WeiboSession.invalidateRequests();
  }
}

@ObservedV2
export class AccountManager {
  @Trace accounts: AccountSummary[] = [];
  @Trace activeUserId: string = '';
  @Trace addingAccount: boolean = false;
  private records: StoredAccountRecord[] = [];
  private initialized: boolean = false;
  private previousUserId: string = '';
  private imageScope: string = 'guest';

  private readonly session: AccountSessionAccess;
  private readonly vault: SecureAccountVault;
  private tail: Promise<void> = Promise.resolve();

  constructor(session: AccountSessionAccess = new AccountSessionAccess(),
    vault: SecureAccountVault = secureAccountVault) {
    this.session = session;
    this.vault = vault;
  }

  private enqueue<T>(action: () => Promise<T>): Promise<T> {
    const result: Promise<T> = this.tail.then<T>(action);
    this.tail = result.then<void, void>((): void => {}, (): void => {});
    return result;
  }

  private enqueueChange(action: () => Promise<boolean>): Promise<boolean> {
    return this.enqueue<boolean>(async (): Promise<boolean> => {
      WeiboSession.beginAccountChange();
      previewImageCache.clear();
      imageFileCache.cancelRequests();
      try {
        return await action();
      } finally {
        WeiboSession.endAccountChange();
      }
    });
  }

  async initialize(context: common.Context): Promise<void> {
    await this.enqueue<void>(async (): Promise<void> => this.initializeCurrent(context));
  }

  private async initializeCurrent(context: common.Context): Promise<void> {
    if (this.initialized) {
      return;
    }
    try {
      await this.vault.initialize(context);
      const payload: AccountVaultPayload = await this.vault.load();
      this.records = payload.accounts.slice();
      this.activeUserId = payload.activeUserId;
    } catch (error) {
      this.records = [];
      this.activeUserId = '';
      hilog.error(ACCOUNT_DOMAIN, ACCOUNT_TAG, 'secure account vault unavailable');
    }
    this.initialized = true;
    this.publish();
  }

  /** 探测与 Cookie 快照在同一队列中，不能被新增、切换或退出打断。 */
  async inspectSession(probe: () => Promise<Result<SessionInfo>>,
    current: () => boolean): Promise<Result<SessionInfo>> {
    return this.enqueue<Result<SessionInfo>>(async (): Promise<Result<SessionInfo>> => {
      if (!current()) {
        return Result.fail<SessionInfo>('');
      }
      const result: Result<SessionInfo> = await probe();
      if (current() && result.success && result.data?.loggedIn) {
        await this.captureCurrent(result.data.userId, current);
      }
      return result;
    });
  }

  private async captureCurrent(userId: string, current: () => boolean = (): boolean => true): Promise<void> {
    if (!this.initialized || userId.length === 0) {
      return;
    }
    const cookies: AccountCookieRecord[] = await this.session.cookies();
    if (!current()) {
      return;
    }
    if (cookies.length === 0) {
      return;
    }
    const record: StoredAccountRecord = new StoredAccountRecord(userId, cookies, Date.now());
    const index: number = this.records.findIndex((item: StoredAccountRecord) => item.userId === userId);
    if (index >= 0) {
      this.records[index] = record;
    } else {
      this.records.push(record);
    }
    this.activeUserId = userId;
    this.addingAccount = false;
    this.previousUserId = '';
    await this.persist();
  }

  async beginAdd(): Promise<boolean> {
    return this.enqueueChange(async (): Promise<boolean> => {
      if (!this.initialized || this.addingAccount) {
        return false;
      }
      if (this.activeUserId.length > 0) {
        await this.captureCurrent(this.activeUserId);
      }
      if (!await this.session.clear()) {
        return false;
      }
      this.previousUserId = this.activeUserId;
      this.addingAccount = true;
      this.activeUserId = '';
      await this.persist();
      return true;
    });
  }

  async cancelAdd(): Promise<boolean> {
    return this.enqueueChange(async (): Promise<boolean> => {
      if (!this.addingAccount) {
        return true;
      }
      const previous: string = this.previousUserId;
      if (previous.length > 0 && !await this.activateCurrent(previous)) {
        return false;
      }
      this.addingAccount = false;
      this.previousUserId = '';
      this.publish();
      return true;
    });
  }

  async activate(userId: string): Promise<boolean> {
    return this.enqueueChange(async (): Promise<boolean> => this.activateCurrent(userId));
  }

  private async activateCurrent(userId: string): Promise<boolean> {
    const record: StoredAccountRecord | undefined =
      this.records.find((item: StoredAccountRecord): boolean => item.userId === userId);
    if (record === undefined || !await this.session.clear()) {
      return false;
    }
    try {
      await this.session.restore(record.cookies);
      this.activeUserId = userId;
      await this.persist();
      return true;
    } catch (error) {
      await this.session.clear();
      this.activeUserId = '';
      this.publish();
      return false;
    }
  }

  async remove(userId: string): Promise<boolean> {
    return this.enqueueChange(async (): Promise<boolean> => this.removeCurrent(userId));
  }

  private async removeCurrent(userId: string): Promise<boolean> {
    if (this.activeUserId === userId) {
      if (!await this.session.clear()) {
        return false;
      }
      this.activeUserId = '';
    }
    videoProgress.removeAccount(userId);
    await imageFileCache.clear(userId);
    writeOperationGuard.removeCompletedAccount(userId);
    this.records = this.records.filter((item: StoredAccountRecord): boolean => item.userId !== userId);
    await this.persist();
    return true;
  }

  async logoutActive(): Promise<boolean> {
    return this.enqueueChange(async (): Promise<boolean> => {
      const active: string = this.activeUserId;
      if (!await this.session.clear()) {
        return false;
      }
      this.activeUserId = '';
      this.addingAccount = false;
      this.previousUserId = '';
      if (active.length > 0) {
        videoProgress.removeAccount(active);
        await imageFileCache.clear(active);
        writeOperationGuard.removeCompletedAccount(active);
        this.records = this.records.filter((item: StoredAccountRecord): boolean => item.userId !== active);
      }
      await this.persist();
      return true;
    });
  }

  private async persist(): Promise<void> {
    try {
      await this.vault.save(new AccountVaultPayload(this.records, this.activeUserId));
    } catch (error) {
      hilog.error(ACCOUNT_DOMAIN, ACCOUNT_TAG, 'secure account vault save failed');
    }
    this.publish();
  }

  private publish(): void {
    videoProgress.setAccount(this.activeUserId);
    const scope: string = this.activeUserId || 'guest';
    if (scope !== this.imageScope) { previewImageCache.clear(); this.imageScope = scope; }
    imageFileCache.setScope(scope);
    this.accounts = this.records.map((item: StoredAccountRecord) =>
      new AccountSummary(item.userId, item.userId === this.activeUserId));
  }
}

export const accountManager: AccountManager = new AccountManager();
