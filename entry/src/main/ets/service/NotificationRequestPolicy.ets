import { NotificationKind } from '../model/NotificationModels';

export class NotificationRequestPolicy {
  static readonly REFERER: string = 'https://m.weibo.cn/message/msglist';
  static readonly DESKTOP_REFERER: string = 'https://weibo.com/at/weibo';

  static listPath(kind: NotificationKind, page: number): string {
    const safePage: number = Math.max(1, page);
    if (kind === NotificationKind.LIKE) {
      return '/ajax/message/attitudes?count=20';
    }
    if (kind === NotificationKind.MENTION) {
      return '/ajax/statuses/mentions?page=' + safePage.toString();
    }
    return '/ajax/message/cmt?page=' + safePage.toString();
  }

  static commentMentionPath(page: number): string {
    return '/ajax/comments/mentions?page=' + Math.max(1, page).toString();
  }

  static likeFallbackPaths(cursor: string = ''): string[] {
    const query: string = '?count=20' + (cursor.length > 0 ? '&max_id=' + encodeURIComponent(cursor) : '');
    return [
      '/ajax/message/attitudes' + query,
      '/ajax/message/like' + query,
      '/ajax/message/likes' + query
    ];
  }

  static unreadPath(): string {
    return '/api/remind/unread';
  }
}
