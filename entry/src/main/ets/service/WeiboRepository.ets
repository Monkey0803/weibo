import {
  ApiFailureKind,
  CommentLoadMode,
  CommentPageResult,
  FeedKind,
  PageResult,
  Result,
  SearchKind,
  SessionInfo,
  SocialTextContent,
  WeiboComment,
  WeiboHotTopic,
  WeiboPost,
  WeiboUser
} from '../model/WeiboModels';
import {
  NotificationKind,
  NotificationPageResult,
  NotificationUnreadCounts,
  WeiboNotification
} from '../model/NotificationModels';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { WeiboHttpClient, weiboHttpClient } from './WeiboHttpClient';
import { WeiboParser } from './WeiboParser';
import { WeiboResponseDiagnostics } from './WeiboResponseDiagnostics';
import { WeiboSession } from './WeiboSession';
import { WeiboRequestPolicy, WeiboWriteRequest } from './WeiboRequestPolicy';
import { composeImageUploadService, ComposePreparedUploadImage } from './ComposeImageUploadService';
import { NotificationRequestPolicy } from './NotificationRequestPolicy';
import { WeiboNotificationParser } from './WeiboNotificationParser';
import {
  DirectMessage,
  DirectMessageConversationPage,
  DirectMessagePage
} from '../model/DirectMessageModels';
import { DirectMessageRequestPolicy } from './DirectMessageRequestPolicy';
import { WeiboDirectMessageParser } from './WeiboDirectMessageParser';

interface WeiboUploadedPicture {
  pid?: string;
}

interface WeiboPictureUploadEnvelope {
  pic?: WeiboUploadedPicture;
  pic_id?: string;
}

const REPOSITORY_DOMAIN: number = 0x0000;
const REPOSITORY_TAG: string = 'WeiboRepo';

export class WeiboRepository {
  private readonly client: WeiboHttpClient = weiboHttpClient;
  private static readonly BASIC_COMMENT_CURSOR_PREFIX: string = 'basic:';
  private static readonly HOT_COMMENT_CURSOR_PREFIX: string = 'hot:';

  async session(): Promise<Result<SessionInfo>> {
    await WeiboSession.refresh();
    const response: Result<string> = await this.client.get(WeiboSession.MOBILE_ORIGIN + '/api/config');
    if (!response.success || !response.data) {
      return Result.fail<SessionInfo>(response.message, response.authRequired,
        response.failureKind, response.statusCode);
    }
    try {
      return Result.ok<SessionInfo>(WeiboParser.parseSession(response.data));
    } catch (error) {
      return this.parseFailure<SessionInfo>('session.config', response.data);
    }
  }

  async feed(kind: FeedKind, page: number, cursor: string): Promise<Result<PageResult<WeiboPost>>> {
    if (kind === FeedKind.FOLLOWING) {
      const url: string = WeiboSession.MOBILE_ORIGIN + WeiboRequestPolicy.followingFeedPath(cursor);
      const response: Result<string> = await this.client.get(url, WeiboRequestPolicy.followingFeedReferer());
      return this.parseFollowingPostPage(response);
    }
    let url: string = WeiboSession.MOBILE_ORIGIN +
      '/api/container/getIndex?containerid=102803&page=' + page.toString();
    if (cursor.length > 0) {
      url += '&since_id=' + encodeURIComponent(cursor);
    }
    return this.parsePostPage(await this.client.get(url), page, 'feed.hot');
  }

  async search(keyword: string, page: number,
    kind: SearchKind = SearchKind.COMPREHENSIVE): Promise<Result<PageResult<WeiboPost>>> {
    const container: string = '100103type=' + kind.toString() + '&q=' + encodeURIComponent(keyword);
    const url: string = WeiboSession.MOBILE_ORIGIN + '/api/container/getIndex?containerid=' + container +
      '&page_type=searchall&page=' + page.toString();
    return this.parsePostPage(await this.client.get(url), page, 'search.posts');
  }

  async postDetail(postId: string): Promise<Result<WeiboPost>> {
    const response: Result<string> = await this.client.get(
      WeiboSession.MOBILE_ORIGIN + WeiboRequestPolicy.statusDetailPath(postId),
      WeiboRequestPolicy.statusReferer(postId));
    if (!response.success || !response.data) {
      return Result.fail<WeiboPost>(response.message, response.authRequired,
        response.failureKind, response.statusCode);
    }
    try {
      const post: WeiboPost = WeiboParser.parsePost(response.data);
      const embeddedFullText: SocialTextContent =
        WeiboParser.parseEmbeddedLongTextContent(response.data, post.id);
      await this.loadFullText(post, embeddedFullText);
      if (post.repost) {
        const embeddedRepostText: SocialTextContent =
          WeiboParser.parseEmbeddedLongTextContent(response.data, post.repost.id);
        await this.loadFullText(post.repost, embeddedRepostText);
      }
      return Result.ok<WeiboPost>(post);
    } catch (error) {
      return this.parseFailure<WeiboPost>('post.detail', response.data);
    }
  }

  async comments(postId: string, mid: string, cursor: string): Promise<Result<CommentPageResult>> {
    const contentId: string = mid.length > 0 ? mid : postId;
    if (cursor.startsWith(WeiboRepository.BASIC_COMMENT_CURSOR_PREFIX)) {
      const pageText: string = cursor.substring(WeiboRepository.BASIC_COMMENT_CURSOR_PREFIX.length);
      const page: number = Number.parseInt(pageText);
      return this.basicComments(contentId, Number.isNaN(page) ? 1 : page);
    }
    const hotCursor: string = cursor.startsWith(WeiboRepository.HOT_COMMENT_CURSOR_PREFIX) ?
      cursor.substring(WeiboRepository.HOT_COMMENT_CURSOR_PREFIX.length) : cursor;
    const hot: Result<CommentPageResult> = await this.hotComments(contentId, hotCursor);
    if (hot.success || cursor.length > 0 || hot.failureKind === ApiFailureKind.NETWORK) {
      return hot;
    }
    return this.basicComments(contentId, 1);
  }

  private async hotComments(contentId: string, cursor: string): Promise<Result<CommentPageResult>> {
    let url: string = WeiboSession.MOBILE_ORIGIN + '/comments/hotflow?id=' + encodeURIComponent(contentId) +
      '&mid=' + encodeURIComponent(contentId) + '&max_id_type=0';
    if (cursor.length > 0) {
      url += '&max_id=' + encodeURIComponent(cursor);
    }
    const referer: string = WeiboRequestPolicy.statusReferer(contentId);
    const response: Result<string> = await this.client.get(url, referer);
    if (!response.success || !response.data) {
      return Result.fail<CommentPageResult>(response.message, response.authRequired,
        response.failureKind, response.statusCode);
    }
    try {
      const page: PageResult<WeiboComment> = WeiboParser.parseComments(response.data);
      const nextCursor: string = page.hasMore ? WeiboRepository.HOT_COMMENT_CURSOR_PREFIX + page.nextCursor : '';
      const normalized: PageResult<WeiboComment> = new PageResult<WeiboComment>(page.items, nextCursor, page.hasMore);
      return Result.ok<CommentPageResult>(new CommentPageResult(normalized, CommentLoadMode.HOT));
    } catch (error) {
      return this.parseFailure<CommentPageResult>('comments.hot', response.data);
    }
  }

  private async basicComments(contentId: string, pageNumber: number): Promise<Result<CommentPageResult>> {
    const url: string = WeiboSession.MOBILE_ORIGIN + '/api/comments/show?id=' + encodeURIComponent(contentId) +
      '&page=' + pageNumber.toString() + '&count=' + WeiboRequestPolicy.PAGE_SIZE.toString();
    const referer: string = WeiboRequestPolicy.statusReferer(contentId);
    const response: Result<string> = await this.client.get(url, referer);
    if (!response.success || !response.data) {
      return Result.fail<CommentPageResult>(response.message, response.authRequired,
        response.failureKind, response.statusCode);
    }
    try {
      const page: PageResult<WeiboComment> = WeiboParser.parseBasicComments(response.data, pageNumber);
      const nextCursor: string = page.hasMore ? WeiboRepository.BASIC_COMMENT_CURSOR_PREFIX + page.nextCursor : '';
      const normalized: PageResult<WeiboComment> = new PageResult<WeiboComment>(page.items, nextCursor, page.hasMore);
      return Result.ok<CommentPageResult>(new CommentPageResult(normalized, CommentLoadMode.BASIC));
    } catch (error) {
      return this.parseFailure<CommentPageResult>('comments.basic', response.data);
    }
  }

  async profile(userId: string): Promise<Result<WeiboUser>> {
    const url: string = WeiboSession.MOBILE_ORIGIN + '/api/container/getIndex?type=uid&value=' +
      encodeURIComponent(userId) + '&containerid=100505' + encodeURIComponent(userId);
    const response: Result<string> = await this.client.get(url);
    if (!response.success || !response.data) {
      return Result.fail<WeiboUser>(response.message, response.authRequired,
        response.failureKind, response.statusCode);
    }
    let user: WeiboUser;
    try {
      user = WeiboParser.parseUser(response.data);
    } catch (error) {
      return this.parseFailure<WeiboUser>('profile.summary', response.data);
    }
    const detail: Result<string> = await this.client.get(WeiboSession.DESKTOP_ORIGIN +
      '/ajax/profile/detail?uid=' + encodeURIComponent(userId));
    if (detail.success && detail.data) {
      try {
        WeiboParser.mergeUserDetail(user, detail.data);
      } catch (error) {
        this.logResponseDrift('profile.detail', detail.data, 'PARSE_FAILED');
      }
    }
    return Result.ok<WeiboUser>(user);
  }

  async userPosts(userId: string, page: number): Promise<Result<PageResult<WeiboPost>>> {
    const url: string = WeiboSession.MOBILE_ORIGIN + '/api/container/getIndex?type=uid&value=' +
      encodeURIComponent(userId) + '&containerid=107603' + encodeURIComponent(userId) +
      '&page=' + page.toString();
    return this.parsePostPage(await this.client.get(url), page, 'profile.posts');
  }

  async notifications(kind: NotificationKind, page: number,
    cursor: string = ''): Promise<Result<NotificationPageResult>> {
    if (kind === NotificationKind.LIKE) {
      return this.notificationFromCandidates(NotificationRequestPolicy.likeFallbackPaths(cursor), kind, page);
    }
    const primary: Result<NotificationPageResult> = await this.notificationPageAt(
      NotificationRequestPolicy.listPath(kind, page), kind, page);
    if (kind !== NotificationKind.MENTION) {
      return primary;
    }
    const comments: Result<NotificationPageResult> = await this.notificationPageAt(
      NotificationRequestPolicy.commentMentionPath(page), kind, page);
    if (primary.success && primary.data && comments.success && comments.data) {
      return Result.ok<NotificationPageResult>(this.mergeNotificationPages(primary.data, comments.data, page));
    }
    return primary.success ? primary : comments;
  }

  private async notificationFromCandidates(paths: string[], kind: NotificationKind,
    page: number): Promise<Result<NotificationPageResult>> {
    let last: Result<NotificationPageResult> = Result.fail<NotificationPageResult>('');
    for (let index: number = 0; index < paths.length; index++) {
      last = await this.notificationPageAt(paths[index], kind, page);
      if (last.success || last.authRequired || last.failureKind === ApiFailureKind.NETWORK) {
        return last;
      }
    }
    return last;
  }

  private async notificationPageAt(path: string, kind: NotificationKind,
    page: number): Promise<Result<NotificationPageResult>> {
    const response: Result<string> = await this.client.get(
      WeiboSession.DESKTOP_ORIGIN + path, NotificationRequestPolicy.DESKTOP_REFERER);
    if (!response.success || !response.data) {
      return Result.fail<NotificationPageResult>(response.message, response.authRequired,
        response.failureKind, response.statusCode);
    }
    try {
      return Result.ok<NotificationPageResult>(WeiboNotificationParser.parsePage(response.data, kind, page));
    } catch (error) {
      return this.parseFailure<NotificationPageResult>('notifications.' + kind.toString() + path, response.data);
    }
  }

  private mergeNotificationPages(first: NotificationPageResult, second: NotificationPageResult,
    page: number): NotificationPageResult {
    const items: WeiboNotification[] = first.items.slice();
    const ids: Set<string> = new Set<string>();
    items.forEach((item: WeiboNotification): void => { ids.add(item.id); });
    second.items.forEach((item: WeiboNotification): void => {
      if (!ids.has(item.id)) {
        ids.add(item.id);
        items.push(item);
      }
    });
    const hasMore: boolean = first.hasMore || second.hasMore;
    const nextCursor: string = first.nextCursor.length > 0 ? first.nextCursor : second.nextCursor;
    return new NotificationPageResult(items, hasMore ? page + 1 : page, hasMore, nextCursor);
  }

  async notificationUnreadCounts(): Promise<Result<NotificationUnreadCounts>> {
    const response: Result<string> = await this.client.get(
      WeiboSession.MOBILE_ORIGIN + NotificationRequestPolicy.unreadPath(),
      NotificationRequestPolicy.REFERER);
    if (!response.success || !response.data) {
      return Result.fail<NotificationUnreadCounts>(response.message, response.authRequired,
        response.failureKind, response.statusCode);
    }
    try {
      return Result.ok<NotificationUnreadCounts>(WeiboNotificationParser.parseUnread(response.data));
    } catch (error) {
      return this.parseFailure<NotificationUnreadCounts>('notifications.unread', response.data);
    }
  }

  async directMessageConversations(cursor: string = ''): Promise<Result<DirectMessageConversationPage>> {
    const response: Result<string> = await this.client.get(
      DirectMessageRequestPolicy.API_ORIGIN + DirectMessageRequestPolicy.contactsPath(cursor),
      DirectMessageRequestPolicy.REFERER);
    if (!response.success || !response.data) {
      return Result.fail<DirectMessageConversationPage>(response.message, response.authRequired,
        response.failureKind, response.statusCode);
    }
    this.logResponseShape('direct_messages.contacts', response.data);
    try {
      return Result.ok<DirectMessageConversationPage>(
        WeiboDirectMessageParser.parseConversations(response.data));
    } catch (error) {
      return this.parseFailure<DirectMessageConversationPage>('direct_messages.contacts', response.data);
    }
  }

  async directMessages(userId: string, currentUserId: string,
    maxId: string = ''): Promise<Result<DirectMessagePage>> {
    const response: Result<string> = await this.client.get(
      DirectMessageRequestPolicy.API_ORIGIN + DirectMessageRequestPolicy.conversationPath(userId, maxId),
      DirectMessageRequestPolicy.REFERER);
    if (!response.success || !response.data) {
      return Result.fail<DirectMessagePage>(response.message, response.authRequired,
        response.failureKind, response.statusCode);
    }
    this.logResponseShape('direct_messages.conversation', response.data);
    try {
      return Result.ok<DirectMessagePage>(WeiboDirectMessageParser.parseMessages(response.data, currentUserId));
    } catch (error) {
      return this.parseFailure<DirectMessagePage>('direct_messages.conversation', response.data);
    }
  }

  async sendDirectMessage(userId: string, currentUserId: string,
    text: string): Promise<Result<DirectMessage>> {
    const response: Result<string> = await this.client.post(
      DirectMessageRequestPolicy.API_ORIGIN + DirectMessageRequestPolicy.sendPath(),
      DirectMessageRequestPolicy.sendBody(userId, text), DirectMessageRequestPolicy.REFERER);
    if (!response.success || !response.data) {
      return Result.fail<DirectMessage>(response.message, response.authRequired,
        response.failureKind, response.statusCode);
    }
    try {
      return Result.ok<DirectMessage>(WeiboDirectMessageParser.parseSent(response.data, currentUserId));
    } catch (error) {
      return this.parseFailure<DirectMessage>('direct_messages.send', response.data);
    }
  }

  async like(postId: string, liked: boolean): Promise<Result<boolean>> {
    return this.mutate(WeiboRequestPolicy.like(postId, liked));
  }

  async createComment(postId: string, text: string): Promise<Result<boolean>> {
    return this.mutate(WeiboRequestPolicy.comment(postId, text));
  }

  async createCommentDetail(postId: string, text: string): Promise<Result<WeiboComment>> {
    const request: WeiboWriteRequest = WeiboRequestPolicy.comment(postId, text);
    const response: Result<string> = await this.client.post(
      WeiboSession.MOBILE_ORIGIN + request.path, request.body, request.referer);
    if (!response.success || !response.data) {
      return Result.fail<WeiboComment>(response.message, response.authRequired,
        response.failureKind, response.statusCode);
    }
    try {
      const comment: WeiboComment = WeiboParser.parseCreatedComment(response.data);
      return comment.id.length > 0 ? Result.ok<WeiboComment>(comment) :
        this.parseFailure<WeiboComment>('comment.create', response.data);
    } catch (error) {
      return this.parseFailure<WeiboComment>('comment.create', response.data);
    }
  }

  async commentReplies(postId: string, commentId: string,
    cursor: string): Promise<Result<PageResult<WeiboComment>>> {
    let url: string = WeiboSession.MOBILE_ORIGIN + '/comments/hotFlowChild?cid=' +
      encodeURIComponent(commentId) + '&max_id_type=0';
    if (cursor.length > 0) {
      url += '&max_id=' + encodeURIComponent(cursor);
    }
    const referer: string = WeiboRequestPolicy.statusReferer(postId) +
      '?cid=' + encodeURIComponent(commentId);
    const response: Result<string> = await this.client.get(url, referer);
    if (!response.success || !response.data) {
      return Result.fail<PageResult<WeiboComment>>(response.message, response.authRequired,
        response.failureKind, response.statusCode);
    }
    try {
      return Result.ok<PageResult<WeiboComment>>(WeiboParser.parseCommentReplies(response.data));
    } catch (error) {
      return this.parseFailure<PageResult<WeiboComment>>('comments.replies', response.data);
    }
  }

  async hotTopics(): Promise<Result<WeiboHotTopic[]>> {
    const response: Result<string> = await this.client.get(
      WeiboSession.DESKTOP_ORIGIN + '/ajax/side/hotSearch');
    if (!response.success || !response.data) {
      return Result.fail<WeiboHotTopic[]>(response.message, response.authRequired,
        response.failureKind, response.statusCode);
    }
    try {
      return Result.ok<WeiboHotTopic[]>(WeiboParser.parseHotTopics(response.data));
    } catch (error) {
      return this.parseFailure<WeiboHotTopic[]>('hot.search', response.data);
    }
  }

  async socialUsers(userId: string, followers: boolean, page: number): Promise<Result<PageResult<WeiboUser>>> {
    const url: string = WeiboSession.DESKTOP_ORIGIN +
      WeiboRequestPolicy.socialUsersPath(userId, followers, page);
    const response: Result<string> = await this.client.get(url);
    if (!response.success || !response.data) {
      return Result.fail<PageResult<WeiboUser>>(response.message, response.authRequired,
        response.failureKind, response.statusCode);
    }
    try {
      return Result.ok<PageResult<WeiboUser>>(WeiboParser.parseUsers(response.data, page));
    } catch (error) {
      return this.parseFailure<PageResult<WeiboUser>>('social.users', response.data);
    }
  }

  async reposts(postId: string, page: number): Promise<Result<PageResult<WeiboPost>>> {
    const url: string = WeiboSession.MOBILE_ORIGIN + '/api/statuses/repostTimeline?id=' +
      encodeURIComponent(postId) + '&page=' + page.toString() + '&count=20';
    const response: Result<string> = await this.client.get(url);
    if (!response.success && !response.authRequired && response.failureKind === ApiFailureKind.API_REJECTED &&
      WeiboRequestPolicy.isEmptyRepostPageMessage(response.message)) {
      return Result.ok<PageResult<WeiboPost>>(new PageResult<WeiboPost>([], '', false));
    }
    return this.parsePostPage(response, page, 'post.reposts');
  }

  async follow(userId: string, following: boolean): Promise<Result<boolean>> {
    const path: string = following ? '/ajax/friendships/destory' : '/ajax/friendships/create';
    const key: string = following ? 'uid=' : 'friend_uid=';
    return this.mutateAt(WeiboSession.DESKTOP_ORIGIN, path, key + encodeURIComponent(userId));
  }

  async favorite(postId: string, favorited: boolean): Promise<Result<boolean>> {
    const path: string = favorited ? '/ajax/statuses/destoryFavorites' : '/ajax/statuses/createFavorites';
    return this.mutateAt(WeiboSession.DESKTOP_ORIGIN, path, 'id=' + encodeURIComponent(postId));
  }

  async uploadPicture(filePath: string, fileName: string, contentType: string): Promise<Result<string>> {
    let prepared: ComposePreparedUploadImage;
    try {
      prepared = await composeImageUploadService.prepare(filePath, fileName);
    } catch (error) {
      hilog.error(REPOSITORY_DOMAIN, REPOSITORY_TAG,
        'request diagnostic: code=UPLOAD_PREPARE_FAILED operation=picture.upload');
      return Result.fail<string>('', false, ApiFailureKind.PARSE);
    }
    const response: Result<string> = prepared.contentType === 'image/gif' ?
      await this.client.postDesktopPicture(prepared.bytes, prepared.contentType) :
      await this.client.postMobilePicture(prepared.bytes, prepared.fileName, prepared.contentType);
    if (!response.success || !response.data) {
      return Result.fail<string>(response.message, response.authRequired,
        response.failureKind, response.statusCode);
    }
    try {
      const json: string = this.pictureUploadJson(response.data);
      const root: WeiboPictureUploadEnvelope = JSON.parse(json) as WeiboPictureUploadEnvelope;
      const desktopPictureId: string = this.desktopPictureId(json);
      const pictureId: string = root.pic_id ?? root.pic?.pid ?? desktopPictureId;
      return pictureId.length > 0 ? Result.ok<string>(pictureId) :
        this.parseFailure<string>('picture.upload', response.data);
    } catch (error) {
      return this.parseFailure<string>('picture.upload', response.data);
    }
  }

  private pictureUploadJson(content: string): string {
    const objectStart: number = content.indexOf('{');
    const objectEnd: number = content.lastIndexOf('}');
    return objectStart >= 0 && objectEnd >= objectStart ? content.substring(objectStart, objectEnd + 1) : content;
  }

  private desktopPictureId(content: string): string {
    try {
      const root: Record<string, Object> = JSON.parse(content) as Record<string, Object>;
      const data: Record<string, Object> = root['data'] as Record<string, Object>;
      const pictures: Record<string, Object> = data?.['pics'] as Record<string, Object>;
      const first: Record<string, Object> = pictures?.['pic_1'] as Record<string, Object>;
      return (first?.['pid'] as string) ?? '';
    } catch (error) {
      return '';
    }
  }

  async publish(text: string, pictureIds: string[] = []): Promise<Result<WeiboPost>> {
    const request: WeiboWriteRequest = WeiboRequestPolicy.publish(text, pictureIds);
    const response: Result<string> = await this.client.post(
      WeiboSession.MOBILE_ORIGIN + request.path,
      request.body, request.referer);
    if (!response.success || !response.data) {
      return Result.fail<WeiboPost>(response.message, response.authRequired,
        response.failureKind, response.statusCode);
    }
    try {
      const post: WeiboPost = WeiboParser.parseCreatedPost(response.data);
      return post.id.length > 0 ? Result.ok<WeiboPost>(post) :
        this.parseFailure<WeiboPost>('post.publish', response.data);
    } catch (error) {
      return this.parseFailure<WeiboPost>('post.publish', response.data);
    }
  }

  async deletePost(postId: string, mid: string): Promise<Result<boolean>> {
    return this.mutate(WeiboRequestPolicy.deletePost(postId, mid));
  }

  async repost(postId: string, mid: string, content: string): Promise<Result<boolean>> {
    return this.mutate(WeiboRequestPolicy.repost(postId, mid, content));
  }

  private async loadFullText(post: WeiboPost, embeddedFallback: SocialTextContent): Promise<void> {
    if (!post.isLongText || post.id.length === 0) {
      return;
    }
    const response: Result<string> = await this.client.get(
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
      this.logResponseDrift('post.long_text', response.data, 'PARSE_FAILED');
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

  private async mutate(request: WeiboWriteRequest): Promise<Result<boolean>> {
    return this.mutateAt(WeiboSession.MOBILE_ORIGIN, request.path, request.body, request.referer);
  }

  private async mutateAt(origin: string, path: string, body: string,
    referer: string = ''): Promise<Result<boolean>> {
    const response: Result<string> = await this.client.post(origin + path, body, referer);
    if (!response.success || !response.data) {
      return Result.fail<boolean>(response.message, response.authRequired,
        response.failureKind, response.statusCode);
    }
    try {
      if (WeiboParser.isSuccessfulMutation(response.data)) {
        return Result.ok<boolean>(true);
      }
      this.logResponseDrift('mutation' + path, response.data, 'UNEXPECTED_RESULT');
      return Result.fail<boolean>('', false, ApiFailureKind.API_REJECTED);
    } catch (error) {
      return this.parseFailure<boolean>('mutation' + path, response.data);
    }
  }

  private parsePostPage(response: Result<string>, page: number,
    operation: string): Result<PageResult<WeiboPost>> {
    if (!response.success || !response.data) {
      return Result.fail<PageResult<WeiboPost>>(response.message, response.authRequired,
        response.failureKind, response.statusCode);
    }
    try {
      return Result.ok<PageResult<WeiboPost>>(WeiboParser.parsePosts(response.data, page));
    } catch (error) {
      return this.parseFailure<PageResult<WeiboPost>>(operation, response.data);
    }
  }

  private parseFollowingPostPage(response: Result<string>): Result<PageResult<WeiboPost>> {
    if (!response.success || !response.data) {
      return Result.fail<PageResult<WeiboPost>>(response.message, response.authRequired,
        response.failureKind, response.statusCode);
    }
    try {
      return Result.ok<PageResult<WeiboPost>>(WeiboParser.parseFollowingPosts(response.data));
    } catch (error) {
      return this.parseFailure<PageResult<WeiboPost>>('feed.following', response.data);
    }
  }

  private parseFailure<T>(operation: string, content: string): Result<T> {
    this.logResponseDrift(operation, content, 'PARSE_FAILED');
    return Result.fail<T>('', false, ApiFailureKind.PARSE);
  }

  private logResponseDrift(operation: string, content: string, code: string): void {
    hilog.error(REPOSITORY_DOMAIN, REPOSITORY_TAG,
      'response diagnostic: code=%{public}s operation=%{public}s shape=%{public}s',
      code, operation, WeiboResponseDiagnostics.fingerprint(content));
  }

  private logResponseShape(operation: string, content: string): void {
    hilog.info(REPOSITORY_DOMAIN, REPOSITORY_TAG,
      'response shape: operation=%{public}s shape=%{public}s',
      operation, WeiboResponseDiagnostics.fingerprint(content));
  }
}

export const weiboRepository: WeiboRepository = new WeiboRepository();
