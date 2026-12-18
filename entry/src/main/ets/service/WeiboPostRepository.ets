import { PostInteractionRead } from './PostInteractionStore';
import { accountManager } from './AccountManager';
import { WeiboWriteOperation } from './WriteOperationGuard';
import { ApiFailureKind, FeedKind, PageResult, Result, SearchKind, SocialTextContent, WeiboHotTopic, WeiboPost } from '../model/WeiboModels';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { WeiboParser } from './WeiboParser';
import { WeiboSession } from './WeiboSession';
import { WeiboRequestPolicy } from './WeiboRequestPolicy';
import { WeiboRepositoryContext } from './WeiboRepositoryContext';

const REPOSITORY_DOMAIN: number = 0x0000;
const REPOSITORY_TAG: string = 'WeiboRepo';

export class WeiboPostRepository {
  private readonly context: WeiboRepositoryContext;

  constructor(context: WeiboRepositoryContext) { this.context = context; }

  async feed(kind: FeedKind, page: number, cursor: string): Promise<Result<PageResult<WeiboPost>>> {
    const read: PostInteractionRead = this.context.interactions.beginRead();
    if (kind === FeedKind.FOLLOWING) {
      const url: string = WeiboSession.MOBILE_ORIGIN + WeiboRequestPolicy.followingFeedPath(cursor);
      const response: Result<string> = await this.context.client.sharedList(url, WeiboRequestPolicy.followingFeedReferer());
      return this.parseFollowingPostPage(response, read);
    }
    let url: string = WeiboSession.MOBILE_ORIGIN +
      '/api/container/getIndex?containerid=102803&openApp=0&page=' + page.toString();
    if (cursor.length > 0) {
      url += '&since_id=' + encodeURIComponent(cursor);
    }
    return this.parsePostPage(await this.context.client.sharedList(url), page, 'feed.hot', read);
  }

  async search(keyword: string, page: number,
    kind: SearchKind = SearchKind.COMPREHENSIVE): Promise<Result<PageResult<WeiboPost>>> {
    const read: PostInteractionRead = this.context.interactions.beginRead();
    const url: string = WeiboSession.MOBILE_ORIGIN + WeiboRequestPolicy.searchPath(keyword, page, kind);
    return this.parsePostPage(await this.context.client.sharedList(url), page, 'search.posts', read);
  }

  async postDetail(postId: string, includeFullText: boolean = true): Promise<Result<WeiboPost>> {
    return this.readPostDetail(postId, includeFullText, true);
  }

  async postInteractionSnapshot(postId: string): Promise<Result<WeiboPost>> {
    return this.readPostDetail(postId, false, false);
  }

  private async readPostDetail(postId: string, includeFullText: boolean,
    synchronize: boolean): Promise<Result<WeiboPost>> {
    const read: PostInteractionRead = this.context.interactions.beginRead();
    const response: Result<string> = await this.context.client.get(
      WeiboSession.MOBILE_ORIGIN + WeiboRequestPolicy.statusDetailPath(postId),
      WeiboRequestPolicy.statusReferer(postId));
    if (!response.success || !response.data) {
      return Result.fail<WeiboPost>(response.message, response.authRequired,
        response.failureKind, response.statusCode, '', response.retryAfterMs);
    }
    try {
      const post: WeiboPost = WeiboParser.parsePost(response.data);
      if (includeFullText) {
        const embeddedFullText: SocialTextContent =
          WeiboParser.parseEmbeddedLongTextContent(response.data, post.id);
        await this.loadFullText(post, embeddedFullText);
        if (post.repost) {
          const embeddedRepostText: SocialTextContent =
            WeiboParser.parseEmbeddedLongTextContent(response.data, post.repost.id);
          await this.loadFullText(post.repost, embeddedRepostText);
        }
      }
      hilog.info(REPOSITORY_DOMAIN, REPOSITORY_TAG,
        'post interaction read: likedType=%{public}s likedTrue=%{public}s likedFalse=%{public}s likes=%{public}d',
        typeof post.liked, post.liked === true ? 'yes' : 'no', post.liked === false ? 'yes' : 'no', post.likesCount);
      if (synchronize) { this.context.interactions.accept(post, read); }
      return Result.ok<WeiboPost>(post);
    } catch (error) {
      return this.context.parseFailure<WeiboPost>('post.detail', response.data);
    }
  }

  async userPosts(userId: string, page: number): Promise<Result<PageResult<WeiboPost>>> {
    const read: PostInteractionRead = this.context.interactions.beginRead();
    const url: string = WeiboSession.MOBILE_ORIGIN + '/api/container/getIndex?type=uid&value=' +
      encodeURIComponent(userId) + '&containerid=107603' + encodeURIComponent(userId) +
      '&page=' + page.toString();
    return this.parsePostPage(await this.context.client.get(url), page, 'profile.posts', read);
  }

  async hotTopics(): Promise<Result<WeiboHotTopic[]>> {
    const response: Result<string> = await this.context.client.sharedList(
      WeiboSession.DESKTOP_ORIGIN + '/ajax/side/hotSearch');
    if (!response.success || !response.data) {
      return Result.fail<WeiboHotTopic[]>(response.message, response.authRequired,
        response.failureKind, response.statusCode, '', response.retryAfterMs);
    }
    try {
      return Result.ok<WeiboHotTopic[]>(WeiboParser.parseHotTopics(response.data));
    } catch (error) {
      return this.context.parseFailure<WeiboHotTopic[]>('hot.search', response.data);
    }
  }

  async reposts(postId: string, page: number): Promise<Result<PageResult<WeiboPost>>> {
    const read: PostInteractionRead = this.context.interactions.beginRead();
    const url: string = WeiboSession.MOBILE_ORIGIN + '/api/statuses/repostTimeline?id=' +
      encodeURIComponent(postId) + '&page=' + page.toString() + '&count=20';
    const response: Result<string> = await this.context.client.get(url);
    if (!response.success && !response.authRequired && response.failureKind === ApiFailureKind.API_REJECTED &&
      WeiboRequestPolicy.isEmptyRepostPageMessage(response.message)) {
      return Result.ok<PageResult<WeiboPost>>(new PageResult<WeiboPost>([], '', false));
    }
    return this.parsePostPage(response, page, 'post.reposts', read);
  }

  async like(postId: string, liked: boolean): Promise<Result<boolean>> {
    const operation: WeiboWriteOperation = new WeiboWriteOperation(accountManager.activeUserId, 'like', postId, liked.toString());
    return this.context.write<boolean>(operation,
      (): Promise<Result<boolean>> => this.likeCurrent(postId, liked));
  }

  private async likeCurrent(postId: string, liked: boolean): Promise<Result<boolean>> {
    return this.context.mutate(WeiboRequestPolicy.like(postId, liked));
  }

  async favorites(accountId: string, page: number): Promise<Result<PageResult<WeiboPost>>> {
    if (accountId.length === 0 || accountId !== accountManager.activeUserId) {
      return Result.fail<PageResult<WeiboPost>>('', true, ApiFailureKind.AUTH_EXPIRED);
    }
    const read: PostInteractionRead = this.context.interactions.beginRead();
    const response: Result<string> = await this.context.client.get(WeiboSession.DESKTOP_ORIGIN +
      '/ajax/favorites/all_fav?uid=' + encodeURIComponent(accountId) + '&page=' + page.toString(),
      WeiboSession.DESKTOP_ORIGIN + '/fav');
    if (!response.success || !response.data) {
      return Result.fail<PageResult<WeiboPost>>(response.message, response.authRequired,
        response.failureKind, response.statusCode, '', response.retryAfterMs);
    }
    try {
      const parsed: PageResult<WeiboPost> = WeiboParser.parseFavorites(response.data, page);
      this.context.interactions.acceptAll(parsed.items.filter((post: WeiboPost): boolean => !post.unavailable), read);
      return Result.ok<PageResult<WeiboPost>>(parsed);
    } catch (_) { return this.context.parseFailure<PageResult<WeiboPost>>('favorites.list', response.data); }
  }

  async favorite(postId: string, favorited: boolean): Promise<Result<boolean>> {
    const operation: WeiboWriteOperation = new WeiboWriteOperation(accountManager.activeUserId, 'favorite', postId, favorited.toString());
    return this.context.write<boolean>(operation,
      (): Promise<Result<boolean>> => this.favoriteCurrent(postId, favorited));
  }

  private async favoriteCurrent(postId: string, favorited: boolean): Promise<Result<boolean>> {
    const path: string = favorited ? '/ajax/statuses/destoryFavorites' : '/ajax/statuses/createFavorites';
    return this.context.mutateAt(WeiboSession.DESKTOP_ORIGIN, path, 'id=' + encodeURIComponent(postId));
  }

  async deletePost(postId: string, mid: string): Promise<Result<boolean>> {
    const operation: WeiboWriteOperation = new WeiboWriteOperation(accountManager.activeUserId, 'delete', postId, '');
    return this.context.write<boolean>(operation,
      (): Promise<Result<boolean>> => this.deletePostCurrent(postId, mid));
  }

  private async deletePostCurrent(postId: string, mid: string): Promise<Result<boolean>> {
    return this.context.mutate(WeiboRequestPolicy.deletePost(postId, mid));
  }

  async repost(postId: string, mid: string, content: string): Promise<Result<boolean>> {
    const operation: WeiboWriteOperation = new WeiboWriteOperation(accountManager.activeUserId, 'repost', postId, content);
    return this.context.write<boolean>(operation,
      (): Promise<Result<boolean>> => this.repostCurrent(postId, mid, content));
  }

  private async repostCurrent(postId: string, mid: string, content: string): Promise<Result<boolean>> {
    return this.context.mutate(WeiboRequestPolicy.repost(postId, mid, content));
  }

  private async loadFullText(post: WeiboPost, embeddedFallback: SocialTextContent): Promise<void> {
    if (!post.isLongText || post.id.length === 0) {
      return;
    }
    const response: Result<string> = await this.context.client.get(
      WeiboSession.MOBILE_ORIGIN + WeiboRequestPolicy.longTextPath(post.id),
      WeiboRequestPolicy.statusReferer(post.id));
    if (!response.success || !response.data) {
      if (!this.applyFullText(post, embeddedFallback)) {
        post.fullTextUnavailable = true;
      }
      return;
    }
    try {
      const fullText: SocialTextContent = WeiboParser.parseLongTextContent(response.data);
      if (!this.applyFullText(post, fullText) && !this.applyFullText(post, embeddedFallback)) {
        post.fullTextUnavailable = true;
      }
    } catch (error) {
      this.context.logResponseDrift('post.long_text', response.data, 'PARSE_FAILED');
      if (!this.applyFullText(post, embeddedFallback)) {
        post.fullTextUnavailable = true;
      }
    }
  }

  private applyFullText(post: WeiboPost, content: SocialTextContent): boolean {
    if (content.text.length === 0) {
      return false;
    }
    post.text = content.text;
    post.textEntities = content.entities;
    post.fullTextUnavailable = false;
    return true;
  }

  private parsePostPage(response: Result<string>, page: number,
    operation: string, read: PostInteractionRead): Result<PageResult<WeiboPost>> {
    if (!response.success || !response.data) {
      return Result.fail<PageResult<WeiboPost>>(response.message, response.authRequired,
        response.failureKind, response.statusCode, '', response.retryAfterMs);
    }
    try {
      const parsed: PageResult<WeiboPost> = WeiboParser.parsePosts(response.data, page);
      this.context.interactions.acceptAll(parsed.items, read);
      return Result.ok<PageResult<WeiboPost>>(parsed);
    } catch (error) {
      return this.context.parseFailure<PageResult<WeiboPost>>(operation, response.data);
    }
  }

  private parseFollowingPostPage(response: Result<string>, read: PostInteractionRead): Result<PageResult<WeiboPost>> {
    if (!response.success || !response.data) {
      return Result.fail<PageResult<WeiboPost>>(response.message, response.authRequired,
        response.failureKind, response.statusCode, '', response.retryAfterMs);
    }
    try {
      const parsed: PageResult<WeiboPost> = WeiboParser.parseFollowingPosts(response.data);
      this.context.interactions.acceptAll(parsed.items, read);
      return Result.ok<PageResult<WeiboPost>>(parsed);
    } catch (error) {
      return this.context.parseFailure<PageResult<WeiboPost>>('feed.following', response.data);
    }
  }
}
