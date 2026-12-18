import { ListMerge } from './ListMerge';
import { ApiFailureKind, Result } from '../model/WeiboModels';
import { NotificationKind, NotificationPageResult, NotificationUnreadCounts, WeiboNotification } from '../model/NotificationModels';
import { WeiboSession } from './WeiboSession';
import { NotificationRequestPolicy } from './NotificationRequestPolicy';
import { WeiboNotificationParser } from './WeiboNotificationParser';
import { WeiboRepositoryContext } from './WeiboRepositoryContext';

export class WeiboNotificationRepository {
  private readonly context: WeiboRepositoryContext;

  constructor(context: WeiboRepositoryContext) { this.context = context; }

  async notifications(kind: NotificationKind, page: number,
    cursor: string = ''): Promise<Result<NotificationPageResult>> {
    if (kind === NotificationKind.LIKE) {
      return this.notificationFromCandidates(NotificationRequestPolicy.likeFallbackPaths(cursor), kind, page);
    }
    const primary: Result<NotificationPageResult> = await this.notificationPageAt(
      NotificationRequestPolicy.listPath(kind, page), kind, page);
    if (kind !== NotificationKind.MENTION || WeiboRepositoryContext.stopsReadFallback<NotificationPageResult>(primary)) {
      return primary;
    }
    const comments: Result<NotificationPageResult> = await this.notificationPageAt(
      NotificationRequestPolicy.commentMentionPath(page), kind, page);
    if (WeiboRepositoryContext.stopsReadFallback<NotificationPageResult>(comments) &&
      (comments.failureKind !== ApiFailureKind.NETWORK || !primary.success ||
        primary.data === undefined || primary.data.items.length === 0)) { return comments; }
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
      if (last.success || WeiboRepositoryContext.stopsReadFallback<NotificationPageResult>(last)) {
        return last;
      }
    }
    return last;
  }

  private async notificationPageAt(path: string, kind: NotificationKind,
    page: number): Promise<Result<NotificationPageResult>> {
    const response: Result<string> = await this.context.client.get(
      WeiboSession.DESKTOP_ORIGIN + path, NotificationRequestPolicy.DESKTOP_REFERER);
    if (!response.success || !response.data) {
      return Result.fail<NotificationPageResult>(response.message, response.authRequired,
        response.failureKind, response.statusCode, '', response.retryAfterMs);
    }
    try {
      return Result.ok<NotificationPageResult>(WeiboNotificationParser.parsePage(response.data, kind, page));
    } catch (error) {
      return this.context.parseFailure<NotificationPageResult>('notifications.' + kind.toString() + path, response.data);
    }
  }

  private mergeNotificationPages(first: NotificationPageResult, second: NotificationPageResult,
    page: number): NotificationPageResult {
    const items: WeiboNotification[] = ListMerge.appendUnique<WeiboNotification>(first.items, second.items,
      (item: WeiboNotification): string => item.id);
    const hasMore: boolean = first.hasMore || second.hasMore;
    const nextCursor: string = first.nextCursor.length > 0 ? first.nextCursor : second.nextCursor;
    return new NotificationPageResult(items, hasMore ? page + 1 : page, hasMore, nextCursor);
  }

  async notificationUnreadCounts(): Promise<Result<NotificationUnreadCounts>> {
    const response: Result<string> = await this.context.client.get(
      WeiboSession.MOBILE_ORIGIN + NotificationRequestPolicy.unreadPath(),
      NotificationRequestPolicy.REFERER);
    if (!response.success || !response.data) {
      return Result.fail<NotificationUnreadCounts>(response.message, response.authRequired,
        response.failureKind, response.statusCode, '', response.retryAfterMs);
    }
    try {
      return Result.ok<NotificationUnreadCounts>(WeiboNotificationParser.parseUnread(response.data));
    } catch (error) {
      return this.context.parseFailure<NotificationUnreadCounts>('notifications.unread', response.data);
    }
  }
}
