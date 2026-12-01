import { ApiFailureKind, LoadState, Result, SessionInfo } from '../model/WeiboModels';
import { weiboRepository } from '../service/WeiboRepository';
import { common } from '@kit.AbilityKit';
import { AccountSummary } from '../model/AccountModels';
import { accountManager } from '../service/AccountManager';
import { notificationCenterViewModel } from './NotificationCenterViewModel';
import { directMessageListViewModel } from './DirectMessageListViewModel';
import { feedViewModel } from './FeedViewModel';

@ObservedV2
export class AuthViewModel {
  @Trace loggedIn: boolean = false;
  @Trace userId: string = '';
  @Trace state: LoadState = LoadState.IDLE;
  @Trace errorMessage: string = '';
  @Trace failureKind: ApiFailureKind = ApiFailureKind.NONE;
  @Trace accounts: AccountSummary[] = [];
  @Trace addingAccount: boolean = false;

  async initialize(context: common.Context): Promise<void> {
    await accountManager.initialize(context);
    this.syncAccounts();
    await this.refresh();
  }

  async refresh(): Promise<void> {
    this.state = LoadState.LOADING;
    this.errorMessage = '';
    this.failureKind = ApiFailureKind.NONE;
    const result: Result<SessionInfo> = await weiboRepository.session();
    if (result.success && result.data) {
      this.loggedIn = result.data.loggedIn;
      this.userId = result.data.userId;
      feedViewModel.setAccount(this.loggedIn ? this.userId : '');
      this.state = LoadState.READY;
      if (this.loggedIn) {
        await accountManager.captureCurrent(this.userId);
        notificationCenterViewModel.clear(this.userId);
        directMessageListViewModel.clear(this.userId);
        await notificationCenterViewModel.refreshUnread();
      } else {
        notificationCenterViewModel.clear();
        directMessageListViewModel.clear();
      }
      this.syncAccounts();
    } else {
      this.errorMessage = result.message;
      this.failureKind = result.failureKind;
      this.state = LoadState.ERROR;
      if (result.authRequired) {
        feedViewModel.setAccount('');
        notificationCenterViewModel.clear();
        directMessageListViewModel.clear();
      }
    }
  }

  async logout(): Promise<boolean> {
    if (!await accountManager.logoutActive()) {
      return false;
    }
    this.loggedIn = false;
    this.userId = '';
    feedViewModel.setAccount('');
    this.state = LoadState.READY;
    this.errorMessage = '';
    this.failureKind = ApiFailureKind.NONE;
    notificationCenterViewModel.clear();
    directMessageListViewModel.clear();
    return true;
  }

  async beginAddAccount(): Promise<boolean> {
    const started: boolean = await accountManager.beginAdd();
    this.loggedIn = false;
    this.userId = '';
    this.addingAccount = accountManager.addingAccount;
    feedViewModel.setAccount('');
    notificationCenterViewModel.clear();
    directMessageListViewModel.clear();
    this.syncAccounts();
    return started;
  }

  async cancelAddAccount(): Promise<void> {
    await accountManager.cancelAdd();
    this.addingAccount = accountManager.addingAccount;
    if (accountManager.activeUserId.length > 0) {
      await this.refresh();
    }
    this.syncAccounts();
  }

  completeAddAccount(): void {
    this.addingAccount = false;
    this.syncAccounts();
  }

  async switchAccount(userId: string): Promise<boolean> {
    const previousUserId: string = this.userId;
    if (!await accountManager.activate(userId)) {
      return false;
    }
    this.loggedIn = false;
    this.userId = '';
    notificationCenterViewModel.clear();
    directMessageListViewModel.clear();
    await this.refresh();
    if (this.state === LoadState.ERROR) {
      if (previousUserId.length > 0 && previousUserId !== userId) {
        await accountManager.activate(previousUserId);
      }
      feedViewModel.clearProtected();
      this.syncAccounts();
      return false;
    }
    if (!this.loggedIn || this.userId !== userId) {
      await accountManager.remove(userId);
      this.loggedIn = false;
      this.userId = '';
      feedViewModel.setAccount('');
      this.syncAccounts();
      return false;
    }
    this.syncAccounts();
    return true;
  }

  async removeAccount(userId: string): Promise<void> {
    await accountManager.remove(userId);
    if (this.userId === userId) {
      this.loggedIn = false;
      this.userId = '';
      feedViewModel.setAccount('');
      notificationCenterViewModel.clear();
      directMessageListViewModel.clear();
    }
    this.syncAccounts();
  }

  private syncAccounts(): void {
    this.accounts = accountManager.accounts.slice();
    this.addingAccount = accountManager.addingAccount;
  }
}

export const authViewModel: AuthViewModel = new AuthViewModel();
