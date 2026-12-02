import {
  DirectMessageConversation,
  DirectMessageConversationPage
} from '../model/DirectMessageModels';
import { ApiFailureKind, LoadState, Result } from '../model/WeiboModels';
import { weiboRepository } from '../service/WeiboRepository';

export interface DirectMessageListRepository {
  directMessageConversations(cursor?: string): Promise<Result<DirectMessageConversationPage>>;
}

@ObservedV2
export class DirectMessageListViewModel {
  @Trace items: DirectMessageConversation[] = [];
  @Trace state: LoadState = LoadState.IDLE;
  @Trace refreshing: boolean = false;
  @Trace loadingMore: boolean = false;
  @Trace hasMore: boolean = false;
  @Trace errorMessage: string = '';
  @Trace failureKind: ApiFailureKind = ApiFailureKind.NONE;
  @Trace loadMoreFailed: boolean = false;
  private cursor: string = '';
  private accountId: string = '';
  private requestSequence: number = 0;

  private readonly repository: DirectMessageListRepository;

  constructor(repository: DirectMessageListRepository = weiboRepository) {
    this.repository = repository;
  }

  async activate(accountId: string): Promise<void> {
    if (accountId !== this.accountId) {
      this.clear(accountId);
    }
    await this.load(false);
  }

  async refresh(): Promise<void> {
    await this.load(true);
  }

  private async load(refreshing: boolean): Promise<void> {
    const sequence: number = ++this.requestSequence;
    const requestedAccountId: string = this.accountId;
    this.refreshing = refreshing;
    if (!refreshing) {
      this.state = LoadState.LOADING;
    }
    this.errorMessage = '';
    this.failureKind = ApiFailureKind.NONE;
    this.loadingMore = false;
    this.cursor = '';
    this.hasMore = false;
    this.loadMoreFailed = false;
    const result: Result<DirectMessageConversationPage> = await this.repository.directMessageConversations();
    if (sequence !== this.requestSequence || requestedAccountId !== this.accountId) {
      return;
    }
    this.refreshing = false;
    if (result.success && result.data) {
      this.items = result.data.items;
      this.cursor = result.data.nextCursor;
      this.hasMore = result.data.hasMore;
      this.state = this.items.length > 0 ? LoadState.READY : LoadState.EMPTY;
    } else {
      this.errorMessage = result.message;
      this.failureKind = result.failureKind;
      this.state = LoadState.ERROR;
    }
  }

  async loadMore(): Promise<void> {
    if (this.state !== LoadState.READY || this.refreshing || this.loadingMore || !this.hasMore) {
      return;
    }
    const sequence: number = this.requestSequence;
    const requestedAccountId: string = this.accountId;
    const requestedCursor: string = this.cursor;
    this.loadingMore = true;
    this.loadMoreFailed = false;
    const result: Result<DirectMessageConversationPage> =
      await this.repository.directMessageConversations(requestedCursor);
    if (sequence !== this.requestSequence || requestedAccountId !== this.accountId) {
      return;
    }
    if (result.success && result.data) {
      this.items = this.merge(this.items, result.data.items);
      this.cursor = result.data.nextCursor;
      this.hasMore = result.data.hasMore;
    } else {
      this.loadMoreFailed = true;
      this.errorMessage = result.message;
    }
    this.loadingMore = false;
  }

  clear(accountId: string = ''): void {
    this.requestSequence++;
    this.accountId = accountId;
    this.items = [];
    this.state = LoadState.IDLE;
    this.refreshing = false;
    this.loadingMore = false;
    this.hasMore = false;
    this.errorMessage = '';
    this.failureKind = ApiFailureKind.NONE;
    this.loadMoreFailed = false;
    this.cursor = '';
  }

  private merge(current: DirectMessageConversation[],
    incoming: DirectMessageConversation[]): DirectMessageConversation[] {
    const result: DirectMessageConversation[] = current.slice();
    const ids: Set<string> = new Set<string>();
    current.forEach((item: DirectMessageConversation): void => { ids.add(item.user.id); });
    incoming.forEach((item: DirectMessageConversation): void => {
      if (!ids.has(item.user.id)) {
        ids.add(item.user.id);
        result.push(item);
      }
    });
    return result;
  }
}

export const directMessageListViewModel: DirectMessageListViewModel = new DirectMessageListViewModel();
