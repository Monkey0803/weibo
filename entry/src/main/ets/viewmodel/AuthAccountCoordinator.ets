import { videoProgress, VideoProgressService } from '../service/VideoProgressService';
import { feedViewModel } from './FeedViewModel';
import { searchViewModel } from './SearchViewModel';
import { notificationCenterViewModel } from './NotificationCenterViewModel';
import { directMessageListViewModel } from './DirectMessageListViewModel';

export interface AccountProgressTarget {
  setAccount(accountId: string): void;
  invalidateWriter(): void;
}
/** ArkTS 显式实现接口，保留现有第三参数进度实例。 */
export class VideoProgressAccountTarget implements AccountProgressTarget {
  private readonly progress: VideoProgressService;
  constructor(progress: VideoProgressService) { this.progress = progress; }
  setAccount(accountId: string): void { this.progress.setAccount(accountId); }
  invalidateWriter(): void { this.progress.invalidateWriter(); }
}
export interface AccountContentTarget { setAccount(accountId: string): void; }
export interface AccountSearchTarget extends AccountContentTarget { invalidate(): void; }
export interface AccountInboxTarget { clear(accountId?: string): void; }
export interface AccountNotificationTarget extends AccountInboxTarget { refreshUnread(): Promise<void>; }

/** 跨 ViewModel 账号失效传播的唯一组装点；不管理凭据、导航或平台订阅。 */
export class AuthAccountCoordinator {
  private readonly progress: AccountProgressTarget;
  private readonly feed: AccountContentTarget;
  private readonly search: AccountSearchTarget;
  private readonly notifications: AccountNotificationTarget;
  private readonly messages: AccountInboxTarget;

  constructor(progress: AccountProgressTarget = new VideoProgressAccountTarget(videoProgress), feed: AccountContentTarget = feedViewModel,
    search: AccountSearchTarget = searchViewModel, notifications: AccountNotificationTarget = notificationCenterViewModel,
    messages: AccountInboxTarget = directMessageListViewModel) {
    this.progress = progress; this.feed = feed; this.search = search;
    this.notifications = notifications; this.messages = messages;
  }

  invalidate(): void { this.search.invalidate(); this.progress.invalidateWriter(); }
  setProgressAccount(accountId: string): void { this.progress.setAccount(accountId); }
  setContentAccount(accountId: string): void { this.feed.setAccount(accountId); this.search.setAccount(accountId); }
  clearInbox(accountId: string = ''): void { this.notifications.clear(accountId); this.messages.clear(accountId); }
  refreshUnread(): Promise<void> { return this.notifications.refreshUnread(); }
}
