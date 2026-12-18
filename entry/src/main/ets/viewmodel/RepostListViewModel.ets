import { FailurePresentation } from '../service/FailurePresentation';
import { ApiFailureKind } from '../model/WeiboModels';
import { LoadState, PageResult, Result, WeiboPost } from '../model/WeiboModels';
import { weiboRepository } from '../service/WeiboRepository';
import { PostTimelineSorter } from '../service/PostTimelineSorter';

@ObservedV2
export class RepostListViewModel {
  @Trace posts: WeiboPost[] = [];
  @Trace state: LoadState = LoadState.IDLE;
  @Trace loadingMore: boolean = false;
  @Trace hasMore: boolean = false;
  @Trace failureKind: ApiFailureKind = ApiFailureKind.NONE;
  @Trace moreKind: ApiFailureKind = ApiFailureKind.NONE;
  @Trace errorMessage: string = '';
  @Trace loadMoreErrorMessage: string = '';
  @Trace loadMoreFailed: boolean = false;
  private postId: string = '';
  private page: number = 1;
  private requestSequence: number = 0;

  async load(postId: string): Promise<void> {
    const sequence: number = ++this.requestSequence;
    this.postId = postId;
    this.page = 1;
    this.hasMore = false;
    this.loadingMore = false;
    this.state = LoadState.LOADING;
    this.errorMessage = '';
    this.loadMoreErrorMessage = '';
    this.loadMoreFailed = false;
    const result: Result<PageResult<WeiboPost>> = await weiboRepository.reposts(postId, 1);
    if (sequence !== this.requestSequence || postId !== this.postId) {
      return;
    }
    if (result.success && result.data) {
      this.posts = PostTimelineSorter.newestFirst(result.data.items);
      this.page = 1;
      this.hasMore = result.data.hasMore;
      this.state = this.posts.length > 0 ? LoadState.READY : LoadState.EMPTY;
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
    const postId: string = this.postId;
    this.loadingMore = true;
    this.loadMoreErrorMessage = '';
    this.loadMoreFailed = false;
    const next: number = this.page + 1;
    const result: Result<PageResult<WeiboPost>> = await weiboRepository.reposts(postId, next);
    if (sequence !== this.requestSequence || postId !== this.postId) {
      return;
    }
    if (result.success && result.data) {
      this.posts = PostTimelineSorter.mergeNewestFirst(this.posts, result.data.items);
      this.page = next;
      this.hasMore = result.data.hasMore;
    } else {
      this.loadMoreFailed = true;
      this.loadMoreErrorMessage = result.message;
      this.moreKind = FailurePresentation.kind(result);
    }
    this.loadingMore = false;
  }

}
