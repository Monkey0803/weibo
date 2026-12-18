import { FailurePresentation } from '../service/FailurePresentation';
import { ListMerge } from '../service/ListMerge';
import {
  NotificationKind,
  NotificationPageResult,
  NotificationUnreadCounts,
  WeiboNotification
} from '../model/NotificationModels';
import { ApiFailureKind, LoadState, Result } from '../model/WeiboModels';
import { weiboRepository } from '../service/WeiboRepository';

export interface NotificationCenterRepository {
  notifications(kind: NotificationKind, page: number, cursor?: string): Promise<Result<NotificationPageResult>>;
  notificationUnreadCounts(): Promise<Result<NotificationUnreadCounts>>;
}

@ObservedV2
export class NotificationCenterViewModel {
  @Trace kind: NotificationKind = NotificationKind.COMMENT;
  @Trace items: WeiboNotification[] = [];
  @Trace counts: NotificationUnreadCounts = new NotificationUnreadCounts();
  @Trace unreadAvailable: boolean = false;
  @Trace state: LoadState = LoadState.IDLE;
  @Trace refreshing: boolean = false;
  @Trace loadingMore: boolean = false;
  @Trace hasMore: boolean = false;
  @Trace moreKind: ApiFailureKind = ApiFailureKind.NONE;
  @Trace errorMessage: string = '';
  @Trace failureKind: ApiFailureKind = ApiFailureKind.NONE;
  @Trace loadMoreFailed: boolean = false;
  @Trace loadMoreErrorMessage: string = '';
  private nextPage: number = 1;
  private nextCursor: string = '';
  private requestSequence: number = 0;
  private accountId: string = '';
  private unreadSequence: number = 0;

  private readonly repository: NotificationCenterRepository;

  constructor(repository: NotificationCenterRepository = weiboRepository) {
    this.repository = repository;
  }

  async activate(accountId: string): Promise<void> {
    if (accountId !== this.accountId) {
      this.clear(accountId);
    }
    await Promise.all([this.load(false), this.refreshUnread()]);
  }

  async select(kind: NotificationKind): Promise<void> {
    if (kind === this.kind && this.state !== LoadState.IDLE) {
      return;
    }
    this.kind = kind;
    await this.load(false);
  }

  async refresh(): Promise<void> {
    await Promise.all([this.load(true), this.refreshUnread()]);
  }

  async refreshUnread(): Promise<void> {
    const unreadSequence: number = ++this.unreadSequence;
    const requestedAccountId: string = this.accountId;
    const result: Result<NotificationUnreadCounts> = await this.repository.notificationUnreadCounts();
    if (requestedAccountId !== this.accountId || unreadSequence !== this.unreadSequence) {
      return;
    }
    if (result.success && result.data) {
      this.counts = result.data;
      this.unreadAvailable = true;
    } else {
      this.unreadAvailable = false;
    }
  }

  async load(refreshing: boolean): Promise<void> {
    const sequence: number = ++this.requestSequence;
    const requestedKind: NotificationKind = this.kind;
    this.refreshing = refreshing;
    if (!refreshing) {
      this.state = LoadState.LOADING;
    }
    this.errorMessage = '';
    this.failureKind = ApiFailureKind.NONE;
    this.loadingMore = false;
    this.hasMore = false;
    this.loadMoreFailed = false;
    this.loadMoreErrorMessage = '';
    const result: Result<NotificationPageResult> = await this.repository.notifications(requestedKind, 1);
    if (sequence !== this.requestSequence || requestedKind !== this.kind) {
      return;
    }
    this.refreshing = false;
    if (result.success && result.data) {
      this.items = result.data.items;
      this.nextPage = result.data.nextPage;
      this.nextCursor = result.data.nextCursor;
      this.hasMore = result.data.hasMore;
      this.state = this.items.length > 0 ? LoadState.READY : LoadState.EMPTY;
    } else {
      this.errorMessage = result.message;
      this.failureKind = FailurePresentation.kind(result);
      this.state = LoadState.ERROR;
    }
  }

  async loadMore(): Promise<void> {
    if (this.state !== LoadState.READY || this.loadingMore || !this.hasMore) {
      return;
    }
    const sequence: number = this.requestSequence;
    const requestedKind: NotificationKind = this.kind;
    const requestedPage: number = this.nextPage;
    this.loadingMore = true;
    this.loadMoreFailed = false;
    this.loadMoreErrorMessage = '';
    const result: Result<NotificationPageResult> =
      await this.repository.notifications(requestedKind, requestedPage, this.nextCursor);
    if (sequence !== this.requestSequence || requestedKind !== this.kind) {
      return;
    }
    if (result.success && result.data) {
      this.items = this.merge(this.items, result.data.items);
      this.nextPage = result.data.nextPage;
      this.nextCursor = result.data.nextCursor;
      this.hasMore = result.data.hasMore;
    } else {
      this.loadMoreFailed = true;
      this.loadMoreErrorMessage = result.message;
      this.moreKind = FailurePresentation.kind(result);
    }
    this.loadingMore = false;
  }

  clear(accountId: string = ''): void {
    this.unreadSequence++;
    this.unreadAvailable = false;
    this.requestSequence++;
    this.accountId = accountId;
    this.kind = NotificationKind.COMMENT;
    this.items = [];
    this.counts = new NotificationUnreadCounts();
    this.state = LoadState.IDLE;
    this.refreshing = false;
    this.loadingMore = false;
    this.hasMore = false;
    this.errorMessage = '';
    this.failureKind = ApiFailureKind.NONE;
    this.loadMoreFailed = false;
    this.loadMoreErrorMessage = '';
    this.nextPage = 1;
    this.nextCursor = '';
  }

  private merge(current: WeiboNotification[], incoming: WeiboNotification[]): WeiboNotification[] {
    return ListMerge.appendUnique<WeiboNotification>(current, incoming,
      (item: WeiboNotification): string => item.id);
  }
}

export const notificationCenterViewModel: NotificationCenterViewModel = new NotificationCenterViewModel();
