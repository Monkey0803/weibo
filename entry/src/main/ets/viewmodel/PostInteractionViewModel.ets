import { hilog } from '@kit.PerformanceAnalysisKit';
import { PostInteractionRepository, PostInteractionStore, postInteractionStore } from '../service/PostInteractionStore';
import { WriteVerificationSnapshot } from '../service/WriteOperationGuard';
import { WeiboSession } from '../service/WeiboSession';
import { ApiFailureKind, Result, WeiboPost, PostInteractionState } from '../model/WeiboModels';
import { weiboRepository } from '../service/WeiboRepository';
export { PostInteractionState } from '../model/WeiboModels';

export { PostInteractionRepository } from '../service/PostInteractionStore';

@ObservedV2
export class PostInteractionViewModel {
  private readonly repository: PostInteractionRepository;
  private readonly store: PostInteractionStore;

  constructor(repository: PostInteractionRepository = weiboRepository, capacity: number = 512,
    store: PostInteractionStore = new PostInteractionStore(capacity)) {
    this.repository = repository;
    this.store = store;
  }

  remember(post: WeiboPost): void {
    this.stateFor(post);
  }

  syncVerified(post: WeiboPost, snapshot: WriteVerificationSnapshot): void {
    const state: PostInteractionState | undefined = this.stateFor(post);
    if (state !== undefined) { this.store.touch(state); }
    if (snapshot.liked !== undefined) { if (state !== undefined) { state.liked = snapshot.liked; state.confirmedLiked = undefined; } post.liked = snapshot.liked; }
    if (snapshot.favorited !== undefined) { if (state !== undefined) { state.favorited = snapshot.favorited; } post.favorited = snapshot.favorited; }
    if (snapshot.likesCount !== undefined) { if (state !== undefined) { state.likesCount = snapshot.likesCount; } post.likesCount = snapshot.likesCount; }
    if (snapshot.repostsCount !== undefined) { if (state !== undefined) { state.repostsCount = snapshot.repostsCount; } post.repostsCount = snapshot.repostsCount; }
  }

  stateFor(post: WeiboPost): PostInteractionState | undefined { return this.store.stateFor(post); }

  commentsCount(post: WeiboPost): number { return this.stateFor(post)?.commentsCount ?? post.commentsCount; }

  liked(post: WeiboPost): boolean {
    const state: PostInteractionState | undefined = this.stateFor(post);
    return state !== undefined ? state.liked : post.liked;
  }

  likesCount(post: WeiboPost): number {
    const state: PostInteractionState | undefined = this.stateFor(post);
    return state !== undefined ? state.likesCount : post.likesCount;
  }

  repostsCount(post: WeiboPost): number {
    const state: PostInteractionState | undefined = this.stateFor(post);
    return state !== undefined ? state.repostsCount : post.repostsCount;
  }

  favorited(post: WeiboPost): boolean {
    const state: PostInteractionState | undefined = this.stateFor(post);
    return state !== undefined ? state.favorited : post.favorited;
  }

  deleted(post: WeiboPost): boolean {
    const state: PostInteractionState | undefined = this.stateFor(post);
    return state !== undefined && state.deleted;
  }

  pending(postId: string): boolean {
    return this.store.pending(postId);
  }

  private async mutate(post: WeiboPost, action: () => Promise<Result<boolean>>,
    apply: (state: PostInteractionState) => void): Promise<Result<boolean>> {
    const state: PostInteractionState | undefined = this.stateFor(post);
    if (state === undefined || state.pending) { return Result.fail<boolean>(''); }
    const generation: number = WeiboSession.generation();
    this.store.touch(state);
    state.pending = true;
    let succeeded: boolean = false;
    try {
      const result: Result<boolean> = await action();
      if (generation !== WeiboSession.generation() || !this.store.current(state)) {
        return Result.fail<boolean>('', true, ApiFailureKind.AUTH_EXPIRED);
      }
      if (result.success) {
        succeeded = true;
        apply(state);
        this.store.touch(state);
        this.store.copyToPost(post, state);
      }
      return result;
    } finally {
      // 只结束本次持有的状态，不解除后来创建的同 ID 请求。
      state.pending = false;
      if (this.store.current(state) && !state.deleted && succeeded) { this.store.refresh(post, this.repository); }
    }
  }

  async toggleLike(post: WeiboPost): Promise<Result<boolean>> {
    const liked: boolean = this.liked(post);
    hilog.info(0x0000, 'PostInteraction', 'like intent: direction=%{public}s pending=%{public}s',
      liked ? 'destroy' : 'create', this.pending(post.id) ? 'yes' : 'no');
    const result: Result<boolean> = await this.mutate(post, (): Promise<Result<boolean>> => this.repository.like(post.id, liked),
      (state: PostInteractionState): void => {
        state.liked = !liked;
        state.confirmedLiked = state.liked;
        state.likesCount = Math.max(0, state.likesCount + (liked ? -1 : 1));
      });
    hilog.info(0x0000, 'PostInteraction', 'like result: direction=%{public}s success=%{public}s failureKind=%{public}d waitMs=%{public}d',
      liked ? 'destroy' : 'create', result.success ? 'yes' : 'no', result.failureKind, result.retryAfterMs);
    return result;
  }

  clear(): void { this.store.clear(); }

  async repostResult(post: WeiboPost, content: string): Promise<Result<boolean>> {
    return this.mutate(post, (): Promise<Result<boolean>> => this.repository.repost(post.id, post.mid, content.trim()),
      (state: PostInteractionState): void => { state.repostsCount++; });
  }

  async repost(post: WeiboPost, content: string): Promise<boolean> {
    return (await this.repostResult(post, content)).success;
  }

  async toggleFavorite(post: WeiboPost): Promise<Result<boolean>> {
    const favorited: boolean = this.favorited(post);
    return this.mutate(post, (): Promise<Result<boolean>> => this.repository.favorite(post.id, favorited),
      (state: PostInteractionState): void => { state.favorited = !favorited; });
  }

  async deletePost(post: WeiboPost): Promise<Result<boolean>> {
    return this.mutate(post, (): Promise<Result<boolean>> => this.repository.deletePost(post.id, post.mid),
      (state: PostInteractionState): void => { state.deleted = true; });
  }
}

export const postInteractionViewModel: PostInteractionViewModel = new PostInteractionViewModel(weiboRepository, 512, postInteractionStore);
