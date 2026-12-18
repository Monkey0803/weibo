import { PostInteractionState, Result, WeiboPost } from '../model/WeiboModels';
import { WeiboSession } from './WeiboSession';

export interface PostInteractionReader {
  postDetail(postId: string, includeFullText?: boolean): Promise<Result<WeiboPost>>;
}

export interface PostInteractionRepository extends PostInteractionReader {
  like(postId: string, liked: boolean): Promise<Result<boolean>>;
  favorite(postId: string, favorited: boolean): Promise<Result<boolean>>;
  repost(postId: string, mid: string, content: string): Promise<Result<boolean>>;
  deletePost(postId: string, mid: string): Promise<Result<boolean>>;
}

export class PostInteractionRead {
  readonly context: Object;
  readonly revision: number;
  readonly order: number;
  readonly generation: number;
  constructor(context: Object, revision: number, order: number) {
    this.context = context;
    this.revision = revision;
    this.order = order;
    this.generation = WeiboSession.generation();
  }
}

class PostCalibration {
  again: boolean = false;
  readonly state: PostInteractionState;
  constructor(state: PostInteractionState) { this.state = state; }
}

/** 唯一共享缓存；Repository 与业务 ViewModel 均可依赖，不引入反向依赖。 */
export class PostInteractionStore {
  private readonly capacity: number;
  private context: Object = new Object();
  private known: Map<string, WeakRef<PostInteractionState>> = new Map<string, WeakRef<PostInteractionState>>();
  private states: Map<string, PostInteractionState> = new Map<string, PostInteractionState>();
  private calibrations: Map<string, PostCalibration> = new Map<string, PostCalibration>();
  private evictions: number = 0;
  private mostRecentId: string = '';
  private revision: number = 0;
  private order: number = 0;
  private generation: number = WeiboSession.generation();

  constructor(capacity: number = 512) { this.capacity = Math.max(1, capacity); }

  private ensureSession(): void {
    if (this.generation !== WeiboSession.generation()) { this.clear(); }
  }

  clear(): void {
    this.evictions = 0; this.mostRecentId = '';
    this.states.clear(); this.known.clear(); this.calibrations.clear();
    this.context = new Object();
    this.generation = WeiboSession.generation();
  }

  beginRead(): PostInteractionRead {
    this.ensureSession();
    return new PostInteractionRead(this.context, this.revision, ++this.order);
  }

  stateFor(post: WeiboPost): PostInteractionState | undefined {
    this.ensureSession();
    if (post.id.length === 0) {
      return undefined;
    }
    // 同一卡片读点赞数、评论数和选中状态时，不重复更新 LRU 或分配弱引用。
    const cached = this.states.get(post.id);
    if (cached !== undefined) {
      if (this.mostRecentId !== post.id) {
        this.states.delete(post.id);
        this.states.set(post.id, cached);
        this.mostRecentId = post.id;
      }
      if (post.interactionState !== cached) { post.interactionState = cached; }
      return cached;
    }
    let state = this.known.get(post.id)?.deref();
    if (state === undefined && post.interactionState?.context === this.context) { state = post.interactionState; }
    if (this.states.size >= this.capacity) {
      let evictable: PostInteractionState | undefined = undefined;
      for (const candidate of this.states.values()) {
        if (!candidate.pending && candidate.pendingComments === 0) {
          evictable = candidate;
          break;
        }
      }
      if (evictable === undefined) { return undefined; }
      this.states.delete(evictable.postId);
      this.known.set(evictable.postId, new WeakRef<PostInteractionState>(evictable));
      if (++this.evictions % 64 === 0) {
        this.known.forEach((reference: WeakRef<PostInteractionState>, key: string): void => {
          if (reference.deref() === undefined) { this.known.delete(key); }
        });
      }
    }
    if (state === undefined) { state = new PostInteractionState(post, this.context); }
    this.known.delete(post.id);
    post.interactionState = state;
    this.states.set(post.id, state);
    this.mostRecentId = post.id;
    return state;
  }

  current(state: PostInteractionState): boolean {
    this.ensureSession();
    return state.context === this.context &&
      (this.states.get(state.postId) ?? this.known.get(state.postId)?.deref()) === state;
  }

  touch(state: PostInteractionState): void { state.revision = ++this.revision; }

  pending(postId: string): boolean { this.ensureSession(); return this.states.get(postId)?.pending ?? false; }

  copyToPost(post: WeiboPost, state: PostInteractionState): void {
    post.liked = state.liked;
    post.likesCount = state.likesCount;
    post.commentsCount = state.commentsCount;
    post.repostsCount = state.repostsCount;
    post.favorited = state.favorited;
  }

  accept(post: WeiboPost, read: PostInteractionRead): void {
    if (read.generation !== WeiboSession.generation() || read.context !== this.context) { return; }
    const state: PostInteractionState | undefined = this.stateFor(post);
    if (state !== undefined) {
      if (!state.pending && !state.deleted && state.revision <= read.revision && state.readOrder <= read.order) {
        const fields = post.interactionFields;
        const hasLiked: boolean = fields === undefined || fields.liked;
        const likeAcknowledged: boolean = state.confirmedLiked === undefined ||
          (hasLiked && post.liked === state.confirmedLiked);
        if (likeAcknowledged) {
          if (hasLiked) { state.liked = post.liked; state.confirmedLiked = undefined; }
          if (fields === undefined || fields.likesCount) { state.likesCount = post.likesCount; }
        }
        if (state.pendingComments === 0 && (fields === undefined || fields.commentsCount)) { state.commentsCount = post.commentsCount; }
        if (fields === undefined || fields.repostsCount) { state.repostsCount = post.repostsCount; }
        if (fields === undefined || fields.favorited) { state.favorited = post.favorited; }
        state.readOrder = read.order;
      }
      this.copyToPost(post, state);
    }
    if (post.repost !== undefined) { this.accept(post.repost, read); }
  }

  acceptAll(posts: WeiboPost[], read: PostInteractionRead): void {
    posts.forEach((post: WeiboPost): void => this.accept(post, read));
  }

  beginComment(post: WeiboPost): PostInteractionState | undefined {
    const state: PostInteractionState | undefined = this.stateFor(post);
    if (state !== undefined) { state.pendingComments++; this.touch(state); }
    return state;
  }

  endComment(state: PostInteractionState): void {
    if (this.current(state)) { state.pendingComments = Math.max(0, state.pendingComments - 1); this.touch(state); }
  }

  commentSucceeded(post: WeiboPost, state: PostInteractionState): void {
    if (!this.current(state)) { return; }
    this.touch(state);
    state.commentsCount++;
    this.copyToPost(post, state);
  }

  /** 成功提示不等待校准；同帖只允许一个读取，期间的新操作最多合并成一次后续读取。 */
  refresh(post: WeiboPost, reader: PostInteractionReader): void {
    const state: PostInteractionState | undefined = this.stateFor(post);
    if (state === undefined || state.deleted) { return; }
    const active: PostCalibration | undefined = this.calibrations.get(post.id);
    if (active !== undefined && active.state === state) { active.again = true; return; }
    const calibration: PostCalibration = new PostCalibration(state);
    this.calibrations.set(post.id, calibration);
    this.calibrate(post, reader, calibration);
  }

  private async calibrate(post: WeiboPost, reader: PostInteractionReader, calibration: PostCalibration): Promise<void> {
    const read: PostInteractionRead = this.beginRead();
    try {
      const result: Result<WeiboPost> = await reader.postDetail(post.id, false);
      if (this.current(calibration.state) && result.success && result.data !== undefined && result.data.id === post.id) {
        this.accept(result.data, read);
        this.copyToPost(post, calibration.state);
      }
    } catch (_error) {
      // 校准失败不改变已确认的写结果，也不自动重试。
    } finally {
      if (this.calibrations.get(post.id) === calibration) {
        this.calibrations.delete(post.id);
        if (calibration.again && this.current(calibration.state)) { this.refresh(post, reader); }
      }
    }
  }
}

export const postInteractionStore: PostInteractionStore = new PostInteractionStore();
