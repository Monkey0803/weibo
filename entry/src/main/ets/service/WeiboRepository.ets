import { ComposeAssistPage } from '../model/ComposeAssistModels';
import { WeiboComposeAssistRepository } from './WeiboComposeAssistRepository';
import { SearchRepository } from './SearchRepositoryContract';
import { PostInteractionRepository, PostInteractionStore, postInteractionStore } from './PostInteractionStore';
import { accountManager } from './AccountManager';
import { WeiboWriteOperation, WriteVerificationSnapshot, WriteOperationGuard, writeOperationGuard } from './WriteOperationGuard';
import { ApiFailureKind, CommentPageResult, FeedKind, PageResult, Result, SearchKind, SessionInfo, WeiboComment, WeiboHotTopic, WeiboPost, WeiboUser } from '../model/WeiboModels';
import { NotificationKind, NotificationPageResult, NotificationUnreadCounts } from '../model/NotificationModels';
import { WeiboHttpClient, weiboHttpClient } from './WeiboHttpClient';
import { WeiboSession } from './WeiboSession';
import { DirectMessage, DirectMessageConversationPage, DirectMessagePage } from '../model/DirectMessageModels';
import { WeiboRepositoryContext } from './WeiboRepositoryContext';
import { WeiboSessionRepository } from './WeiboSessionRepository';
import { WeiboPostRepository } from './WeiboPostRepository';
import { WeiboCommentRepository } from './WeiboCommentRepository';
import { WeiboUserRepository } from './WeiboUserRepository';
import { WeiboNotificationRepository } from './WeiboNotificationRepository';
import { WeiboDirectMessageRepository } from './WeiboDirectMessageRepository';
import { WeiboPublishRepository } from './WeiboPublishRepository';

/** 兼容门面：保留现有构造器、方法和单例；跨业务写结果核实由此协调。 */
export class WeiboRepository implements PostInteractionRepository, SearchRepository {
  private readonly writeGuard: WriteOperationGuard;
  private readonly sessionRepository: WeiboSessionRepository;
  private readonly postRepository: WeiboPostRepository;
  private readonly commentRepository: WeiboCommentRepository;
  private readonly userRepository: WeiboUserRepository;
  private readonly notificationRepository: WeiboNotificationRepository;
  private readonly directmessageRepository: WeiboDirectMessageRepository;
  private readonly composeAssistRepository: WeiboComposeAssistRepository;
  private readonly publishRepository: WeiboPublishRepository;

  constructor(client: WeiboHttpClient = weiboHttpClient, guard: WriteOperationGuard = writeOperationGuard,
    interactions: PostInteractionStore = postInteractionStore) {
    const context: WeiboRepositoryContext = new WeiboRepositoryContext(client, guard, interactions);
    this.writeGuard = guard;
    this.composeAssistRepository = new WeiboComposeAssistRepository(context);
    this.sessionRepository = new WeiboSessionRepository(context);
    this.postRepository = new WeiboPostRepository(context);
    this.commentRepository = new WeiboCommentRepository(context);
    this.userRepository = new WeiboUserRepository(context);
    this.notificationRepository = new WeiboNotificationRepository(context);
    this.directmessageRepository = new WeiboDirectMessageRepository(context);
    this.publishRepository = new WeiboPublishRepository(context);
  }

  async session(): Promise<Result<SessionInfo>> {
    return this.sessionRepository.session();
  }

  async feed(kind: FeedKind, page: number, cursor: string): Promise<Result<PageResult<WeiboPost>>> {
    return this.postRepository.feed(kind, page, cursor);
  }

  async search(keyword: string, page: number,
    kind: SearchKind = SearchKind.COMPREHENSIVE): Promise<Result<PageResult<WeiboPost>>> {
    return this.postRepository.search(keyword, page, kind);
  }

  async searchUsers(keyword: string, page: number): Promise<Result<PageResult<WeiboUser>>> {
    return this.userRepository.searchUsers(keyword, page);
  }

  async searchComposeTopics(keyword: string, page: number): Promise<Result<ComposeAssistPage>> {
    return this.composeAssistRepository.searchComposeTopics(keyword, page);
  }

  async composeEmotions(): Promise<Result<ComposeAssistPage>> {
    return this.composeAssistRepository.composeEmotions();
  }

  async postDetail(postId: string, includeFullText: boolean = true): Promise<Result<WeiboPost>> {
    return this.postRepository.postDetail(postId, includeFullText);
  }

  async postInteractionSnapshot(postId: string): Promise<Result<WeiboPost>> {
    return this.postRepository.postInteractionSnapshot(postId);
  }

  async comments(postId: string, mid: string, cursor: string): Promise<Result<CommentPageResult>> {
    return this.commentRepository.comments(postId, mid, cursor);
  }

  async profile(userId: string): Promise<Result<WeiboUser>> {
    return this.userRepository.profile(userId);
  }

  async userPosts(userId: string, page: number): Promise<Result<PageResult<WeiboPost>>> {
    return this.postRepository.userPosts(userId, page);
  }

  async notifications(kind: NotificationKind, page: number,
    cursor: string = ''): Promise<Result<NotificationPageResult>> {
    return this.notificationRepository.notifications(kind, page, cursor);
  }

  async notificationUnreadCounts(): Promise<Result<NotificationUnreadCounts>> {
    return this.notificationRepository.notificationUnreadCounts();
  }

  async directMessageConversations(cursor: string = ''): Promise<Result<DirectMessageConversationPage>> {
    return this.directmessageRepository.directMessageConversations(cursor);
  }

  async directMessages(userId: string, currentUserId: string,
    maxId: string = ''): Promise<Result<DirectMessagePage>> {
    return this.directmessageRepository.directMessages(userId, currentUserId, maxId);
  }

  async sendDirectMessage(userId: string, currentUserId: string,
    text: string): Promise<Result<DirectMessage>> {
    return this.directmessageRepository.sendDirectMessage(userId, currentUserId, text);
  }

  async like(postId: string, liked: boolean): Promise<Result<boolean>> {
    return this.postRepository.like(postId, liked);
  }

  async createComment(postId: string, text: string): Promise<Result<boolean>> {
    const result: Result<WeiboComment> = await this.createCommentDetail(postId, text);
    return result.success ? Result.ok<boolean>(true) : Result.fail<boolean>(result.message,
      result.authRequired, result.failureKind, result.statusCode, result.writeKey, result.retryAfterMs);
  }

  async createCommentDetail(postId: string, text: string): Promise<Result<WeiboComment>> {
    return this.commentRepository.createCommentDetail(postId, text);
  }

  async commentReplies(postId: string, commentId: string,
    cursor: string): Promise<Result<PageResult<WeiboComment>>> {
    return this.commentRepository.commentReplies(postId, commentId, cursor);
  }

  async hotTopics(): Promise<Result<WeiboHotTopic[]>> {
    return this.postRepository.hotTopics();
  }

  async socialUsers(userId: string, followers: boolean, page: number): Promise<Result<PageResult<WeiboUser>>> {
    return this.userRepository.socialUsers(userId, followers, page);
  }

  async reposts(postId: string, page: number): Promise<Result<PageResult<WeiboPost>>> {
    return this.postRepository.reposts(postId, page);
  }

  async follow(userId: string, following: boolean): Promise<Result<boolean>> {
    return this.userRepository.follow(userId, following);
  }

  async favorites(accountId: string, page: number): Promise<Result<PageResult<WeiboPost>>> {
    return this.postRepository.favorites(accountId, page);
  }

  async favorite(postId: string, favorited: boolean): Promise<Result<boolean>> {
    return this.postRepository.favorite(postId, favorited);
  }

  async uploadPicture(filePath: string, fileName: string, contentType: string): Promise<Result<string>> {
    return this.publishRepository.uploadPicture(filePath, fileName, contentType);
  }

  async publish(text: string, pictureIds: string[] = []): Promise<Result<WeiboPost>> {
    return this.publishRepository.publish(text, pictureIds);
  }

  async deletePost(postId: string, mid: string): Promise<Result<boolean>> {
    return this.postRepository.deletePost(postId, mid);
  }

  async repost(postId: string, mid: string, content: string): Promise<Result<boolean>> {
    return this.postRepository.repost(postId, mid, content);
  }

  async verifyWrite(key: string): Promise<Result<WriteVerificationSnapshot>> {
    const generation: number = WeiboSession.generation();
    const operation: WeiboWriteOperation | undefined = this.writeGuard.operation(key);
    if (operation === undefined || operation.accountId !== accountManager.activeUserId) {
      return Result.fail<WriteVerificationSnapshot>('', true, ApiFailureKind.AUTH_EXPIRED);
    }
    const attempt: number = this.writeGuard.attempt(key);
    let summary: Result<WriteVerificationSnapshot>;
    if (operation.kind === 'publish' || operation.kind === 'repost') {
      const page: Result<PageResult<WeiboPost>> = await this.userPosts(operation.accountId, 1);
      summary = page.success && page.data ? Result.ok<WriteVerificationSnapshot>(new WriteVerificationSnapshot(page.data.items.map(
        (post: WeiboPost): string => post.createdAt + '\n' + post.text).join('\n\n'))) :
        this.verificationFailure<PageResult<WeiboPost>>(page);
    } else if (operation.kind === 'comment') {
      const page: Result<CommentPageResult> = await this.comments(operation.target, operation.target, '');
      summary = page.success && page.data ? Result.ok<WriteVerificationSnapshot>(new WriteVerificationSnapshot(page.data.items.map(
        (comment: WeiboComment): string => comment.user.name + ': ' + comment.text).join('\n\n'))) :
        this.verificationFailure<CommentPageResult>(page);
    } else if (operation.kind === 'message') {
      const page: Result<DirectMessagePage> = await this.directMessages(operation.target, operation.accountId);
      summary = page.success && page.data ? Result.ok<WriteVerificationSnapshot>(new WriteVerificationSnapshot(page.data.items.map(
        (message: DirectMessage): string => message.createdAt + '\n' + message.text).join('\n\n'))) :
        this.verificationFailure<DirectMessagePage>(page);
    } else if (operation.kind === 'follow') {
      const user: Result<WeiboUser> = await this.profile(operation.target);
      if (user.success && user.data) {
        const snapshot: WriteVerificationSnapshot = new WriteVerificationSnapshot(user.data.name);
        snapshot.following = user.data.following;
        snapshot.followersCount = user.data.followersCount;
        summary = Result.ok<WriteVerificationSnapshot>(snapshot);
      } else {
        summary = this.verificationFailure<WeiboUser>(user);
      }
    } else {
      const post: Result<WeiboPost> = await this.postInteractionSnapshot(operation.target);
      const fieldsValid: boolean = !(operation.kind === 'like' && post.data?.interactionFields?.liked === false ||
        operation.kind === 'favorite' && post.data?.interactionFields?.favorited === false);
      if (post.success && post.data && fieldsValid) {
        const snapshot: WriteVerificationSnapshot = new WriteVerificationSnapshot(post.data.text);
        if (operation.kind === 'like') {
          snapshot.liked = post.data.liked;
          if (post.data.interactionFields?.likesCount !== false) { snapshot.likesCount = post.data.likesCount; }
        }
        if (operation.kind === 'favorite') { snapshot.favorited = post.data.favorited; }
        if (operation.kind === 'repost') { snapshot.repostsCount = post.data.repostsCount; }
        summary = Result.ok<WriteVerificationSnapshot>(snapshot);
      } else {
        summary = this.verificationFailure<WeiboPost>(post);
      }
    }
    if (operation.accountId !== accountManager.activeUserId || generation !== WeiboSession.generation()) {
      return Result.fail<WriteVerificationSnapshot>('', true, ApiFailureKind.AUTH_EXPIRED);
    }
    if (summary.success && summary.data) {
      summary.data.verification = this.writeGuard.markVerified(key, attempt);
      if (summary.data.verification === 0) {
        return Result.fail<WriteVerificationSnapshot>('');
      }
    }
    return summary;
  }

  private verificationFailure<T>(source: Result<T>): Result<WriteVerificationSnapshot> {
    return Result.fail<WriteVerificationSnapshot>(source.message, source.authRequired,
      source.success ? ApiFailureKind.PARSE : source.failureKind, source.statusCode,
      source.writeKey, source.retryAfterMs);
  }
}

export const weiboRepository: WeiboRepository = new WeiboRepository();
