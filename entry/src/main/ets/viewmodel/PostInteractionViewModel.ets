import { WriteVerificationSnapshot } from '../service/WriteOperationGuard';
import { WeiboSession } from '../service/WeiboSession';
import { ApiFailureKind, Result, WeiboPost, PostInteractionState } from '../model/WeiboModels';
import { weiboRepository } from '../service/WeiboRepository';
export { PostInteractionState } from '../model/WeiboModels';

export interface PostInteractionRepository {
  like(postId: string, liked: boolean): Promise<Result<boolean>>;
  favorite(postId: string, favorited: boolean): Promise<Result<boolean>>;
  repost(postId: string, mid: string, content: string): Promise<Result<boolean>>;
  deletePost(postId: string, mid: string): Promise<Result<boolean>>;
}

@ObservedV2
export class PostInteractionViewModel {
  private readonly repository: PostInteractionRepository;
  private readonly capacity: number;
  private context: Object = new Object();
  private known: Map<string, WeakRef<PostInteractionState>> = new Map<string, WeakRef<PostInteractionState>>();
  private accesses: number = 0;

  constructor(repository: PostInteractionRepository = weiboRepository, capacity: number = 512) {
    this.repository = repository;
    this.capacity = Math.max(1, capacity);
  }
  private states: Map<string, PostInteractionState> = new Map<string, PostInteractionState>();

  remember(post: WeiboPost): void {
    this.stateFor(post);
  }

  syncVerified(post: WeiboPost, snapshot: WriteVerificationSnapshot): void {
    const state: PostInteractionState | undefined = this.stateFor(post);
    if (snapshot.liked !== undefined) { if (state !== undefined) { state.liked = snapshot.liked; } post.liked = snapshot.liked; }
    if (snapshot.favorited !== undefined) { if (state !== undefined) { state.favorited = snapshot.favorited; } post.favorited = snapshot.favorited; }
    if (snapshot.likesCount !== undefined) { if (state !== undefined) { state.likesCount = snapshot.likesCount; } post.likesCount = snapshot.likesCount; }
    if (snapshot.repostsCount !== undefined) { if (state !== undefined) { state.repostsCount = snapshot.repostsCount; } post.repostsCount = snapshot.repostsCount; }
  }

  stateFor(post: WeiboPost): PostInteractionState | undefined {
    if (post.id.length === 0) {
      return undefined;
    }
    let state: PostInteractionState | undefined = this.states.get(post.id) ?? this.known.get(post.id)?.deref();
    // 弱索引不延长业务对象寿命，定期清除已回收对象留下的 ID；普通强缓存仍有固定容量。
    if (++this.accesses % 64 === 0) {
      this.known.forEach((reference: WeakRef<PostInteractionState>, key: string): void => {
        if (reference.deref() === undefined) { this.known.delete(key); }
      });
    }
    if (state === undefined && post.interactionState?.context === this.context) { state = post.interactionState; }
    if (!this.states.has(post.id) && this.states.size >= this.capacity) {
      const evictable: PostInteractionState | undefined = Array.from(this.states.values()).find(
        (item: PostInteractionState): boolean => !item.pending);
      if (evictable === undefined) { return undefined; }
      this.states.delete(evictable.postId);
    }
    if (state === undefined) { state = new PostInteractionState(post, this.context); }
    else { this.states.delete(post.id); }
    post.interactionState = state;
    this.states.set(post.id, state);
    this.known.set(post.id, new WeakRef<PostInteractionState>(state));
    return state;
  }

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
    const state: PostInteractionState | undefined = this.states.get(postId);
    return state !== undefined && state.pending;
  }

  private async mutate(post: WeiboPost, action: () => Promise<Result<boolean>>,
    apply: (state: PostInteractionState) => void): Promise<Result<boolean>> {
    const state: PostInteractionState | undefined = this.stateFor(post);
    if (state === undefined || state.pending) { return Result.fail<boolean>(''); }
    const generation: number = WeiboSession.generation();
    state.pending = true;
    try {
      const result: Result<boolean> = await action();
      if (generation !== WeiboSession.generation() || this.states.get(post.id) !== state) {
        return Result.fail<boolean>('', true, ApiFailureKind.AUTH_EXPIRED);
      }
      if (result.success) {
        apply(state);
        post.liked = state.liked;
        post.likesCount = state.likesCount;
        post.favorited = state.favorited;
        post.repostsCount = state.repostsCount;
      }
      return result;
    } finally {
      // 只结束本次持有的状态，不解除后来创建的同 ID 请求。
      state.pending = false;
    }
  }

  async toggleLike(post: WeiboPost): Promise<Result<boolean>> {
    const liked: boolean = this.liked(post);
    return this.mutate(post, (): Promise<Result<boolean>> => this.repository.like(post.id, liked),
      (state: PostInteractionState): void => {
        state.liked = !liked;
        state.likesCount = Math.max(0, state.likesCount + (liked ? -1 : 1));
      });
  }

  clear(): void { this.states.clear(); this.known.clear(); this.context = new Object(); }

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

export const postInteractionViewModel: PostInteractionViewModel = new PostInteractionViewModel();
