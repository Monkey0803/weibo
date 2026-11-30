import { common } from '@kit.AbilityKit';
import { webview } from '@kit.ArkWeb';
import { AccountCookieRecord, AccountSummary, AccountVaultPayload, StoredAccountRecord } from '../model/AccountModels';
import { AccountCookiePolicy } from './AccountCookiePolicy';
import { secureAccountVault } from './SecureAccountVault';
import { SessionCookiePolicy } from './SessionCookiePolicy';
import { WeiboSession } from './WeiboSession';
import { hilog } from '@kit.PerformanceAnalysisKit';

const ACCOUNT_DOMAIN: number = 0x0000;
const ACCOUNT_TAG: string = 'AccountManager';

@ObservedV2
export class AccountManager {
  @Trace accounts: AccountSummary[] = [];
  @Trace activeUserId: string = '';
  @Trace addingAccount: boolean = false;
  private records: StoredAccountRecord[] = [];
  private initialized: boolean = false;
  private previousUserId: string = '';

  async initialize(context: common.Context): Promise<void> {
    if (this.initialized) {
      return;
    }
    try {
      await secureAccountVault.initialize(context);
      const payload: AccountVaultPayload = await secureAccountVault.load();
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

  async captureCurrent(userId: string): Promise<void> {
    if (!this.initialized || userId.length === 0) {
      return;
    }
    const source: webview.WebHttpCookie[] = await webview.WebCookieManager.fetchAllCookies(false);
    const cookies: AccountCookieRecord[] = [];
    source.forEach((cookie: webview.WebHttpCookie) => {
      if (SessionCookiePolicy.isWeiboDomain(cookie.domain)) {
        cookies.push(new AccountCookieRecord(cookie.name, cookie.value, cookie.domain, cookie.path,
          cookie.expiresDate, cookie.isSessionCookie, cookie.isHttpOnly, cookie.isSecure));
      }
    });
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
    if (!this.initialized) {
      return false;
    }
    if (this.activeUserId.length > 0) {
      await this.captureCurrent(this.activeUserId);
    }
    this.previousUserId = this.activeUserId;
    this.addingAccount = true;
    this.activeUserId = '';
    await WeiboSession.clear();
    this.publish();
    return true;
  }

  async cancelAdd(): Promise<void> {
    if (!this.addingAccount) {
      return;
    }
    const previous: string = this.previousUserId;
    this.addingAccount = false;
    this.previousUserId = '';
    if (previous.length > 0) {
      await this.activate(previous);
    }
  }

  async activate(userId: string): Promise<boolean> {
    const record: StoredAccountRecord | undefined =
      this.records.find((item: StoredAccountRecord) => item.userId === userId);
    if (record === undefined) {
      return false;
    }
    await WeiboSession.clear();
    try {
      record.cookies.forEach((cookie: AccountCookieRecord) => {
        webview.WebCookieManager.configCookieSync(AccountCookiePolicy.restoreUrl(cookie),
          AccountCookiePolicy.restoreValue(cookie), false, true);
      });
      await webview.WebCookieManager.saveCookieAsync();
      this.activeUserId = userId;
      await this.persist();
      return true;
    } catch (error) {
      await WeiboSession.clear();
      this.activeUserId = '';
      this.publish();
      return false;
    }
  }

  async remove(userId: string): Promise<void> {
    this.records = this.records.filter((item: StoredAccountRecord) => item.userId !== userId);
    if (this.activeUserId === userId) {
      this.activeUserId = '';
      await WeiboSession.clear();
    }
    await this.persist();
  }

  async logoutActive(): Promise<boolean> {
    const active: string = this.activeUserId;
    if (!await WeiboSession.clear()) {
      return false;
    }
    if (active.length > 0) {
      this.records = this.records.filter((item: StoredAccountRecord) => item.userId !== active);
    }
    this.activeUserId = '';
    await this.persist();
    return true;
  }

  private async persist(): Promise<void> {
    try {
      await secureAccountVault.save(new AccountVaultPayload(this.records, this.activeUserId));
    } catch (error) {
      hilog.error(ACCOUNT_DOMAIN, ACCOUNT_TAG, 'secure account vault save failed');
    }
    this.publish();
  }

  private publish(): void {
    this.accounts = this.records.map((item: StoredAccountRecord) =>
      new AccountSummary(item.userId, item.userId === this.activeUserId));
  }
}

export const accountManager: AccountManager = new AccountManager();
