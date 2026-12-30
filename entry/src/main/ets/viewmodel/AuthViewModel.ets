import { AuthAccountCoordinator, VideoProgressAccountTarget } from './AuthAccountCoordinator';
import { videoProgress, VideoProgressService } from '../service/VideoProgressService';
import { ApiFailureKind, LoadState, Result, SessionInfo } from '../model/WeiboModels';
import { weiboRepository } from '../service/WeiboRepository';
import { common } from '@kit.AbilityKit';
import { AccountSummary } from '../model/AccountModels';
import { AccountManager, accountManager } from '../service/AccountManager';

export interface AuthSessionRepository {
  session(): Promise<Result<SessionInfo>>;
}

@ObservedV2
export class AuthViewModel {
  // 首次身份检查完成即通知首页，不等待未读消息，也不改变会话错误状态。
  @Trace startupLoggedIn?: boolean;
  @Trace loggedIn: boolean = false;
  @Trace userId: string = '';
  @Trace state: LoadState = LoadState.IDLE;
  @Trace errorMessage: string = '';
  @Trace failureKind: ApiFailureKind = ApiFailureKind.NONE;
  @Trace accounts: AccountSummary[] = [];
  @Trace addingAccount: boolean = false;

  private readonly manager: AccountManager;
  private readonly coordinator: AuthAccountCoordinator;
  private readonly repository: AuthSessionRepository;
  private sequence: number = 0;
  private transitioning: boolean = false;

  constructor(manager: AccountManager = accountManager, repository: AuthSessionRepository = weiboRepository,
    progress: VideoProgressService = videoProgress,
    coordinator?: AuthAccountCoordinator) {
    this.coordinator = coordinator ?? new AuthAccountCoordinator(new VideoProgressAccountTarget(progress));
    this.manager = manager;
    this.repository = repository;
  }

  async initialize(context: common.Context): Promise<void> {
    await this.manager.initialize(context);
    this.syncAccounts();
    await this.refresh();
  }

  async refresh(): Promise<void> {
    if (this.transitioning) {
      return;
    }
    await this.refreshCurrent(++this.sequence);
  }

  private async refreshCurrent(sequence: number): Promise<void> {
    this.state = LoadState.LOADING;
    this.errorMessage = '';
    this.failureKind = ApiFailureKind.NONE;
    const result: Result<SessionInfo> = await this.manager.inspectSession(
      (): Promise<Result<SessionInfo>> => this.repository.session(),
      (): boolean => sequence === this.sequence);
    if (sequence !== this.sequence) {
      return;
    }
    if (result.success && result.data) {
      this.loggedIn = result.data.loggedIn;
      this.userId = this.loggedIn ? result.data.userId : '';
      this.coordinator.setProgressAccount(this.userId);
      this.coordinator.setContentAccount(this.userId);
      this.state = LoadState.READY;
      if (this.startupLoggedIn === undefined) {
        this.startupLoggedIn = this.loggedIn;
      }
      this.coordinator.clearInbox(this.userId);
      this.syncAccounts();
      if (this.loggedIn) {
        await this.coordinator.refreshUnread();
      }
    } else {
      this.errorMessage = result.message;
      this.failureKind = result.failureKind;
      this.state = LoadState.ERROR;
      this.startupLoggedIn = false;
      if (result.authRequired) {
        this.clearIdentity();
      }
    }
  }

  private beginTransition(): boolean {
    if (this.transitioning) {
      return false;
    }
    this.transitioning = true;
    this.startupLoggedIn = false;
    this.coordinator.invalidate();
    if (this.state === LoadState.LOADING) {
      this.state = this.loggedIn ? LoadState.READY : LoadState.IDLE;
    }
    this.sequence++;
    return true;
  }

  private clearIdentity(): void {
    this.coordinator.setProgressAccount('');
    this.loggedIn = false;
    this.userId = '';
    this.coordinator.setContentAccount('');
    this.coordinator.clearInbox();
  }

  async logout(): Promise<boolean> {
    if (!this.beginTransition()) {
      return false;
    }
    try {
      if (!await this.manager.logoutActive()) {
        return false;
      }
      this.clearIdentity();
      this.state = LoadState.READY;
      this.errorMessage = '';
      this.failureKind = ApiFailureKind.NONE;
      this.syncAccounts();
      return true;
    } finally {
      this.transitioning = false;
    }
  }

  async beginAddAccount(): Promise<boolean> {
    if (!this.beginTransition()) {
      return false;
    }
    try {
      if (!await this.manager.beginAdd()) {
        return false;
      }
      this.clearIdentity();
      this.syncAccounts();
      return true;
    } finally {
      this.transitioning = false;
    }
  }

  async cancelAddAccount(): Promise<void> {
    if (!this.beginTransition()) {
      return;
    }
    try {
      if (await this.manager.cancelAdd() && this.manager.activeUserId.length > 0) {
        await this.refreshCurrent(this.sequence);
      }
      this.syncAccounts();
    } finally {
      this.transitioning = false;
    }
  }

  completeAddAccount(): void {
    this.syncAccounts();
  }

  async switchAccount(userId: string): Promise<boolean> {
    if (!this.beginTransition()) {
      return false;
    }
    const previousUserId: string = this.userId;
    try {
      if (!await this.manager.activate(userId)) {
        if (this.manager.activeUserId.length === 0) {
          this.clearIdentity();
        }
        return false;
      }
      this.clearIdentity();
      await this.refreshCurrent(this.sequence);
      if (this.state === LoadState.ERROR) {
        if (previousUserId.length > 0 && previousUserId !== userId &&
          await this.manager.activate(previousUserId)) {
          await this.refreshCurrent(this.sequence);
        }
        this.syncAccounts();
        return false;
      }
      if (!this.loggedIn || this.userId !== userId) {
        await this.manager.remove(userId);
        this.clearIdentity();
        this.syncAccounts();
        return false;
      }
      this.syncAccounts();
      return true;
    } finally {
      this.transitioning = false;
    }
  }

  async removeAccount(userId: string): Promise<boolean> {
    if (!this.beginTransition()) {
      return false;
    }
    try {
      if (!await this.manager.remove(userId)) {
        return false;
      }
      if (this.userId === userId) {
        this.clearIdentity();
      }
      this.syncAccounts();
      return true;
    } finally {
      this.transitioning = false;
    }
  }

  private syncAccounts(): void {
    this.accounts = this.manager.accounts.slice();
    this.addingAccount = this.manager.addingAccount;
  }
}

export const authViewModel: AuthViewModel = new AuthViewModel();
