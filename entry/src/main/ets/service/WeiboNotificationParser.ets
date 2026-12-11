import { WeiboJson } from './WeiboJson';
import { MediaUrlPolicy } from './MediaUrlPolicy';
import {
  NotificationKind,
  NotificationPageResult,
  NotificationUnreadCounts,
  WeiboNotification
} from '../model/NotificationModels';
import { WeiboUser } from '../model/WeiboModels';
import { SocialTextParser } from './SocialTextParser';

interface NotificationApiUser {
  id?: number | string;
  idstr?: string;
  name?: string;
  screen_name?: string;
  profile_image_url?: string;
  avatar_large?: string;
  avatar_hd?: string;
}

interface NotificationApiStatus {
  id?: number | string;
  idstr?: string;
  mid?: string;
  text?: string;
  text_raw?: string;
  user?: NotificationApiUser;
}

interface NotificationApiPageInfo {
  page_pic?: string;
  content1?: string;
  uidPageInfo?: string;
  content2?: string;
  mblogid?: string;
}

interface NotificationApiItem {
  id?: number | string;
  idstr?: string;
  mid?: string;
  text?: string;
  text_raw?: string;
  created_at?: string;
  user?: NotificationApiUser;
  from_user?: NotificationApiUser;
  status?: NotificationApiStatus;
  mblog?: NotificationApiStatus;
  comment?: NotificationApiItem;
  reply_original_text?: string;
  page_info?: NotificationApiPageInfo;
}

interface NotificationApiData {
  data?: NotificationApiItem[];
  list?: NotificationApiItem[];
  statuses?: NotificationApiItem[];
  comments?: NotificationApiItem[];
  max_id?: number | string;
  max_id_str?: string;
  total_number?: number;
  next_cursor?: number | string;
  unread_message?: NotificationUnreadData;
  cmt?: number;
  comment?: number;
  attitude?: number;
  attitudes?: number | NotificationApiItem[];
  like?: number;
  likes?: number;
  mention_status?: number;
  mention_cmt?: number;
  mention?: number;
  mentions?: number;
}

interface NotificationApiEnvelope {
  ok?: number;
  data?: NotificationApiData | NotificationApiItem[];
  list?: NotificationApiItem[];
  statuses?: NotificationApiItem[];
  comments?: NotificationApiItem[];
  max_id?: number | string;
  max_id_str?: string;
  next_cursor?: number | string;
  unread_message?: NotificationUnreadData;
  cmt?: number;
  comment?: number;
  attitude?: number;
  attitudes?: number;
  like?: number;
  likes?: number;
  mention_status?: number;
  mention_cmt?: number;
  mention?: number;
  mentions?: number;
}

interface NotificationUnreadData {
  cmt?: number;
  comment?: number;
  comments?: number;
  attitude?: number;
  attitudes?: number;
  like?: number;
  likes?: number;
  mention_status?: number;
  mention_cmt?: number;
  mention?: number;
  mentions?: number;
}

export class WeiboNotificationParser {
  static parsePage(content: string, kind: NotificationKind, page: number): NotificationPageResult {
    const root: NotificationApiEnvelope = WeiboJson.parse<NotificationApiEnvelope>(content);
    if (!WeiboNotificationParser.hasItemList(root)) {
      throw new Error('notification list shape changed');
    }
    const items: NotificationApiItem[] = WeiboNotificationParser.items(root);
    if (root.ok === 0 && items.length === 0) {
      throw new Error('notification list rejected');
    }
    const parsed: WeiboNotification[] = [];
    const ids: Set<string> = new Set<string>();
    items.forEach((item: NotificationApiItem, index: number): void => {
      const notification: WeiboNotification = WeiboNotificationParser.item(item, kind, page, index);
      if (!ids.has(notification.id)) {
        ids.add(notification.id);
        parsed.push(notification);
      }
    });
    const cursor: string = WeiboNotificationParser.cursor(root);
    const hasCursor: boolean = cursor.length > 0;
    const hasMore: boolean = kind === NotificationKind.LIKE ? hasCursor : hasCursor || items.length >= 10;
    return new NotificationPageResult(parsed, hasMore ? page + 1 : page, hasMore, cursor);
  }

  private static hasItemList(root: NotificationApiEnvelope): boolean {
    if (Array.isArray(root.data) || root.list !== undefined || root.statuses !== undefined ||
      root.comments !== undefined) {
      return true;
    }
    const data: NotificationApiData | undefined = root.data as NotificationApiData | undefined;
    return data !== undefined && (data.data !== undefined || data.list !== undefined ||
      data.statuses !== undefined || data.comments !== undefined || Array.isArray(data.attitudes));
  }

  static parseUnread(content: string): NotificationUnreadCounts {
    const root: NotificationApiEnvelope = WeiboJson.parse<NotificationApiEnvelope>(content);
    const data: NotificationUnreadData = WeiboNotificationParser.unreadData(root);
    const mentionParts: boolean = data.mention_status !== undefined || data.mention_cmt !== undefined;
    return new NotificationUnreadCounts(
      WeiboNotificationParser.firstCount([data.cmt, data.comment, data.comments]),
      WeiboNotificationParser.firstCount([data.attitude, data.attitudes, data.like, data.likes]),
      mentionParts ? WeiboNotificationParser.firstCount([data.mention_status, data.mention_cmt], true) :
        WeiboNotificationParser.firstCount([data.mention, data.mentions])
    );
  }

  private static items(root: NotificationApiEnvelope): NotificationApiItem[] {
    if (Array.isArray(root.data)) {
      return root.data as NotificationApiItem[];
    }
    const data: NotificationApiData | undefined = root.data as NotificationApiData | undefined;
    if (data !== undefined) {
      if (data.data !== undefined) {
        return data.data;
      }
      if (data.list !== undefined) {
        return data.list;
      }
      if (data.statuses !== undefined) {
        return data.statuses;
      }
      if (data.comments !== undefined) {
        return data.comments;
      }
      if (Array.isArray(data.attitudes)) {
        return data.attitudes as NotificationApiItem[];
      }
    }
    return root.list ?? root.statuses ?? root.comments ?? [];
  }

  private static item(source: NotificationApiItem, kind: NotificationKind,
    page: number, index: number): WeiboNotification {
    const result: WeiboNotification = new WeiboNotification();
    let status: NotificationApiStatus | undefined = source.status ?? source.mblog ?? source.comment?.status;
    if (status === undefined && source.page_info?.mblogid !== undefined) {
      status = {
        idstr: source.page_info.mblogid,
        text_raw: source.page_info.content2
      };
    }
    if (status === undefined && kind === NotificationKind.MENTION) {
      status = WeiboNotificationParser.statusFromItem(source);
    }
    const comment: NotificationApiItem | undefined = source.comment;
    result.kind = kind;
    result.actor = WeiboNotificationParser.user(source.user ?? source.from_user ?? comment?.user ?? status?.user);
    result.text = SocialTextParser.clean(source.text_raw ?? source.text ?? comment?.reply_original_text ??
      comment?.text_raw ?? comment?.text ?? '');
    result.createdAt = source.created_at ?? comment?.created_at ?? '';
    result.targetPostId = WeiboNotificationParser.id(status);
    result.targetPostText = SocialTextParser.clean(comment?.reply_original_text ?? comment?.text_raw ??
      comment?.text ?? status?.text_raw ?? status?.text ?? source.page_info?.content2 ?? '');
    result.id = WeiboNotificationParser.id(source);
    if (result.id.length === 0) {
      if (result.targetPostId.length === 0 && result.actor.id.length === 0) {
        throw new Error('notification identity missing');
      }
      result.id = kind.toString() + '-' + page.toString() + '-' + index.toString() + '-' +
        result.targetPostId + '-' + result.actor.id;
    }
    return result;
  }

  private static statusFromItem(source: NotificationApiItem): NotificationApiStatus {
    return {
      id: source.id,
      idstr: source.idstr,
      mid: source.mid,
      text: source.text,
      text_raw: source.text_raw,
      user: source.user
    };
  }

  private static user(source: NotificationApiUser | undefined): WeiboUser {
    const user: WeiboUser = new WeiboUser();
    if (source === undefined) {
      return user;
    }
    user.id = WeiboNotificationParser.scalar(source.idstr ?? source.id);
    user.name = source.screen_name ?? source.name ?? '';
    user.avatarUrl = MediaUrlPolicy.https(source.avatar_hd ?? source.avatar_large ?? source.profile_image_url ?? '');
    return user;
  }

  private static id(source: NotificationApiItem | NotificationApiStatus | undefined): string {
    if (source === undefined) {
      return '';
    }
    return WeiboNotificationParser.scalar(source.idstr ?? source.id ?? source.mid);
  }

  private static scalar(value: string | number | undefined): string {
    return WeiboJson.id(value);
  }

  private static cursor(root: NotificationApiEnvelope): string {
    if (!Array.isArray(root.data)) {
      const data: NotificationApiData | undefined = root.data as NotificationApiData | undefined;
      const nested: string = WeiboNotificationParser.scalar(data?.next_cursor ?? data?.max_id_str ?? data?.max_id);
      if (nested !== '' && nested !== '0') {
        return nested;
      }
    }
    const direct: string = WeiboNotificationParser.scalar(root.next_cursor ?? root.max_id_str ?? root.max_id);
    return direct === '0' ? '' : direct;
  }

  private static unreadData(root: NotificationApiEnvelope): NotificationUnreadData {
    if (root.unread_message !== undefined) {
      return WeiboNotificationParser.requireUnreadCounts(root.unread_message);
    }
    if (!Array.isArray(root.data)) {
      const data: NotificationApiData | undefined = root.data as NotificationApiData | undefined;
      if (data?.unread_message !== undefined) {
        return WeiboNotificationParser.requireUnreadCounts(data.unread_message);
      }
      if (data !== undefined) {
        const nested: NotificationUnreadData = {
          cmt: data.cmt,
          comment: data.comment,
          attitude: data.attitude,
          attitudes: WeiboNotificationParser.unreadAttitudeCount(data.attitudes),
          like: data.like,
          likes: data.likes,
          mention_status: data.mention_status,
          mention_cmt: data.mention_cmt,
          mention: data.mention,
          mentions: data.mentions
        };
        if (WeiboNotificationParser.hasUnreadCounts(nested)) {
          return WeiboNotificationParser.requireUnreadCounts(nested);
        }
      }
    }
    return WeiboNotificationParser.requireUnreadCounts({
      cmt: root.cmt,
      comment: root.comment,
      attitude: root.attitude,
      attitudes: WeiboNotificationParser.unreadAttitudeCount(root.attitudes),
      like: root.like,
      likes: root.likes,
      mention_status: root.mention_status,
      mention_cmt: root.mention_cmt,
      mention: root.mention,
      mentions: root.mentions
    });
  }

  private static requireUnreadCounts(data: NotificationUnreadData): NotificationUnreadData {
    if (!WeiboNotificationParser.hasUnreadCounts(data)) {
      throw new Error('notification unread shape changed');
    }
    const counts: (number | undefined)[] = [data.cmt, data.comment, data.comments, data.attitude,
      data.attitudes, data.like, data.likes, data.mention_status, data.mention_cmt, data.mention, data.mentions];
    if (counts.some((count: number | undefined): boolean => count !== undefined &&
      (typeof count !== 'number' || !Number.isFinite(count) || count < 0))) {
      throw new Error('invalid notification unread count');
    }
    return data;
  }

  private static unreadAttitudeCount(value: number | NotificationApiItem[] | undefined): number | undefined {
    if (value !== undefined && typeof value !== 'number') { throw new Error('invalid unread attitudes'); }
    return typeof value === 'number' ? value : undefined;
  }

  private static hasUnreadCounts(data: NotificationUnreadData): boolean {
    return data.cmt !== undefined || data.comment !== undefined || data.comments !== undefined ||
      data.attitude !== undefined || data.attitudes !== undefined || data.like !== undefined ||
      data.likes !== undefined || data.mention_status !== undefined || data.mention_cmt !== undefined ||
      data.mention !== undefined || data.mentions !== undefined;
  }

  private static firstCount(values: (number | undefined)[], sum: boolean = false): number {
    let total: number = 0;
    for (let index: number = 0; index < values.length; index++) {
      const value: number | undefined = values[index];
      if (value !== undefined && value > 0) {
        if (!sum) {
          return Math.floor(value);
        }
        total += Math.floor(value);
      }
    }
    return total;
  }
}
