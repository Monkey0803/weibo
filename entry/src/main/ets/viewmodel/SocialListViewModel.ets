import { FailurePresentation } from '../service/FailurePresentation';
import { ApiFailureKind } from '../model/WeiboModels';
import { ListMerge } from '../service/ListMerge';
import { LoadState, PageResult, Result, SocialListKind, WeiboUser } from '../model/WeiboModels';
import { weiboRepository } from '../service/WeiboRepository';

export interface SocialListRepository {
  socialUsers(userId: string, followers: boolean, page: number): Promise<Result<PageResult<WeiboUser>>>;
}

@ObservedV2
export class SocialListViewModel {
  @Trace users: WeiboUser[] = [];
  @Trace state: LoadState = LoadState.IDLE;
  @Trace loadingMore: boolean = false;
  @Trace hasMore: boolean = false;
  @Trace failureKind: ApiFailureKind = ApiFailureKind.NONE;
  @Trace moreKind: ApiFailureKind = ApiFailureKind.NONE;
  @Trace errorMessage: string = '';
  @Trace loadMoreErrorMessage: string = '';
  @Trace loadMoreFailed: boolean = false;
  private userId: string = '';
  private kind: SocialListKind = SocialListKind.FOLLOWING;
  private page: number = 1;
  private requestSequence: number = 0;

  private readonly repository: SocialListRepository;

  constructor(repository: SocialListRepository = weiboRepository) {
    this.repository = repository;
  }

  async load(userId: string, kind: SocialListKind): Promise<void> {
    const sequence: number = ++this.requestSequence;
    this.userId = userId;
    this.kind = kind;
    this.page = 1;
    this.hasMore = false;
    this.loadingMore = false;
    this.state = LoadState.LOADING;
    this.errorMessage = '';
    this.loadMoreErrorMessage = '';
    this.loadMoreFailed = false;
    const result: Result<PageResult<WeiboUser>> = await this.repository.socialUsers(
      userId, kind === SocialListKind.FOLLOWERS, 1);
    if (sequence !== this.requestSequence || userId !== this.userId || kind !== this.kind) {
      return;
    }
    if (result.success && result.data) {
      this.users = result.data.items;
      this.page = 1;
      this.hasMore = result.data.hasMore;
      this.state = this.users.length > 0 ? LoadState.READY : LoadState.EMPTY;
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
    const userId: string = this.userId;
    const kind: SocialListKind = this.kind;
    this.loadingMore = true;
    this.loadMoreErrorMessage = '';
    this.loadMoreFailed = false;
    const next: number = this.page + 1;
    const result: Result<PageResult<WeiboUser>> = await this.repository.socialUsers(
      userId, kind === SocialListKind.FOLLOWERS, next);
    if (sequence !== this.requestSequence || userId !== this.userId || kind !== this.kind) {
      return;
    }
    if (result.success && result.data) {
      this.users = this.merge(this.users, result.data.items);
      this.page = next;
      this.hasMore = result.data.hasMore;
    } else {
      this.loadMoreFailed = true;
      this.loadMoreErrorMessage = result.message;
      this.moreKind = FailurePresentation.kind(result);
    }
    this.loadingMore = false;
  }

  private merge(current: WeiboUser[], incoming: WeiboUser[]): WeiboUser[] {
    return ListMerge.appendUnique<WeiboUser>(current, incoming,
      (user: WeiboUser): string => user.id);
  }
}
