import { FailurePresentation } from '../service/FailurePresentation';
import { WriteVerificationSnapshot } from '../service/WriteOperationGuard';
import { WeiboSession } from '../service/WeiboSession';
import { ApiFailureKind, LoadState, PageResult, Result, WeiboPost, WeiboUser } from '../model/WeiboModels';
import { weiboRepository } from '../service/WeiboRepository';
import { PostTimelineSorter } from '../service/PostTimelineSorter';

/** 微博会把“用户没有公开内容”包装成 API_REJECTED；个人主页应把它展示为空列表。 */
export function isProfilePostPageEmpty(result: Result<PageResult<WeiboPost>>): boolean {
  if (result.failureKind !== ApiFailureKind.API_REJECTED || result.authRequired || result.statusCode >= 400) {
    return false;
  }
  const message: string = result.message.trim().toLowerCase().replace(/[。.!！]+$/, '');
  return ['这里还没有内容', '暂无内容', '暂无数据', '没有数据', '暂无微博', '没有微博',
    'no content', 'no data'].includes(message);
}

export interface ProfileRepository {
  profile(userId: string): Promise<Result<WeiboUser>>;
  userPosts(userId: string, page: number): Promise<Result<PageResult<WeiboPost>>>;
  follow(userId: string, following: boolean): Promise<Result<boolean>>;
}

@ObservedV2
export class ProfileViewModel {
  @Trace user: WeiboUser = new WeiboUser();
  @Trace posts: WeiboPost[] = [];
  @Trace state: LoadState = LoadState.IDLE;
  @Trace profileState: LoadState = LoadState.IDLE;
  @Trace postsState: LoadState = LoadState.IDLE;
  @Trace failureKind: ApiFailureKind = ApiFailureKind.NONE;
  @Trace moreKind: ApiFailureKind = ApiFailureKind.NONE;
  @Trace errorMessage: string = '';
  @Trace postsKind: ApiFailureKind = ApiFailureKind.NONE;
  @Trace postsErrorMessage: string = '';
  @Trace loadingMore: boolean = false;
  @Trace hasMore: boolean = false;
  @Trace loadMoreErrorMessage: string = '';
  @Trace loadMoreFailed: boolean = false;
  @Trace followPending: boolean = false;
  private readonly repository: ProfileRepository;

  constructor(repository: ProfileRepository = weiboRepository) { this.repository = repository; }

  private userId: string = '';
  private page: number = 1;
  private requestSequence: number = 0;

  async load(userId: string): Promise<void> {
    await this.loadPage(userId, false);
  }

  private async loadPage(userId: string, keepProfile: boolean): Promise<void> {
    const sequence: number = ++this.requestSequence;
    const generation: number = WeiboSession.generation();
    this.userId = userId;
    this.followPending = false;
    this.page = 1;
    this.hasMore = false;
    this.loadingMore = false;
    this.loadMoreErrorMessage = '';
    this.loadMoreFailed = false;
    if (userId.length === 0) {
      this.state = LoadState.EMPTY;
      this.profileState = LoadState.EMPTY;
      this.postsState = LoadState.EMPTY;
      return;
    }
    this.state = LoadState.LOADING;
    if (!keepProfile) { this.profileState = LoadState.LOADING; }
    this.postsState = LoadState.LOADING;
    this.errorMessage = '';
    this.postsErrorMessage = '';
    const profile: Result<WeiboUser> = keepProfile ? Result.ok<WeiboUser>(this.user) :
      await this.repository.profile(userId);
    if (sequence !== this.requestSequence || userId !== this.userId || generation !== WeiboSession.generation()) {
      return;
    }
    const posts: Result<PageResult<WeiboPost>> = await this.repository.userPosts(userId, 1);
    if (sequence !== this.requestSequence || userId !== this.userId || generation !== WeiboSession.generation()) {
      return;
    }
    if (profile.success && profile.data) {
      this.user = profile.data;
      this.profileState = LoadState.READY;
    } else {
      this.errorMessage = profile.message;
      this.failureKind = FailurePresentation.kind(profile);
      this.profileState = LoadState.ERROR;
    }
    const postsEmpty: boolean = isProfilePostPageEmpty(posts);
    if (posts.success && posts.data) {
      this.posts = PostTimelineSorter.newestFirst(posts.data.items);
      this.page = 1;
      this.hasMore = posts.data.hasMore;
      this.postsState = this.posts.length > 0 ? LoadState.READY : LoadState.EMPTY;
    } else if (postsEmpty) {
      this.posts = [];
      this.page = 1;
      this.hasMore = false;
      this.postsState = LoadState.EMPTY;
    } else {
      this.postsErrorMessage = posts.message;
      this.postsKind = FailurePresentation.kind(posts);
      this.postsState = LoadState.ERROR;
    }
    if (profile.success || posts.success || postsEmpty) {
      this.state = LoadState.READY;
    } else {
      if (FailurePresentation.requiresLogin(posts)) { this.failureKind = this.postsKind; }
      this.errorMessage = profile.message.length > 0 ? profile.message : posts.message;
      this.state = LoadState.ERROR;
    }
  }

  async retry(): Promise<void> {
    if (this.followPending || this.postsState === LoadState.LOADING) { return; }
    await this.loadPage(this.userId, this.profileState === LoadState.READY && this.postsState === LoadState.ERROR);
  }

  async loadMore(): Promise<void> {
    if (this.postsState !== LoadState.READY || this.loadingMore || !this.hasMore || this.userId.length === 0) {
      return;
    }
    const sequence: number = this.requestSequence;
    const generation: number = WeiboSession.generation();
    const userId: string = this.userId;
    this.loadingMore = true;
    this.loadMoreErrorMessage = '';
    this.loadMoreFailed = false;
    const nextPage: number = this.page + 1;
    const result: Result<PageResult<WeiboPost>> = await this.repository.userPosts(userId, nextPage);
    if (sequence !== this.requestSequence || userId !== this.userId || generation !== WeiboSession.generation()) {
      return;
    }
    if (result.success && result.data) {
      this.posts = PostTimelineSorter.mergeNewestFirst(this.posts, result.data.items);
      this.page = nextPage;
      this.hasMore = result.data.hasMore;
      this.postsState = this.posts.length > 0 ? LoadState.READY : LoadState.EMPTY;
    } else if (isProfilePostPageEmpty(result)) {
      this.hasMore = false;
    } else {
      this.loadMoreFailed = true;
      this.loadMoreErrorMessage = result.message;
      this.moreKind = FailurePresentation.kind(result);
    }
    this.loadingMore = false;
  }

  syncVerified(userId: string, snapshot: WriteVerificationSnapshot): void {
    if (this.user.id !== userId) { return; }
    if (snapshot.following !== undefined) { this.user.following = snapshot.following; }
    if (snapshot.followersCount !== undefined) { this.user.followersCount = snapshot.followersCount; }
  }

  async toggleFollow(): Promise<Result<boolean>> {
    if (this.followPending || this.user.id.length === 0) {
      return Result.fail<boolean>('');
    }
    const requestUser: WeiboUser = this.user;
    const requestSequence: number = this.requestSequence;
    this.followPending = true;
    try {
      const target: WeiboUser = this.user;
      const sequence: number = this.requestSequence;
      const generation: number = WeiboSession.generation();
      const wasFollowing: boolean = target.following;
      const result: Result<boolean> = await this.repository.follow(target.id, wasFollowing);
      if (target !== this.user || sequence !== this.requestSequence || generation !== WeiboSession.generation()) {
        return Result.fail<boolean>('', true, ApiFailureKind.AUTH_EXPIRED);
      }
      if (result.success) {
        this.user.following = !wasFollowing;
        this.user.followersCount = Math.max(0, this.user.followersCount + (wasFollowing ? -1 : 1));
      }
      return result;
    } finally {
      if (this.user === requestUser && requestSequence === this.requestSequence) { this.followPending = false; }
    }
  }

  invalidate(): void {
    this.requestSequence++;
    this.followPending = false;
    this.loadingMore = false;
  }

  clear(): void {
    this.requestSequence += 1;
    this.followPending = false;
    this.userId = '';
    this.user = new WeiboUser();
    this.posts = [];
    this.state = LoadState.IDLE;
    this.profileState = LoadState.IDLE;
    this.postsState = LoadState.IDLE;
    this.hasMore = false;
    this.page = 1;
    this.errorMessage = '';
    this.postsErrorMessage = '';
    this.loadMoreErrorMessage = '';
    this.loadMoreFailed = false;
    this.loadingMore = false;
  }

}

/** 主“我的”页与外层标题栏共享同一份资料状态。 */
export const profileTabViewModel: ProfileViewModel = new ProfileViewModel();
