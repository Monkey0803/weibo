import { ApiUser, WeiboUserParser } from './WeiboUserParser';
import { WeiboJson } from './WeiboJson';
import { WeiboCommentParser } from './WeiboCommentParser';
import { ApiLongTextData, ApiStatus, WeiboPostParser } from './WeiboPostParser';
import {
  PageResult,
  SessionInfo,
  SocialTextContent,
  WeiboComment,
  WeiboHotTopic,
  WeiboPost,
  WeiboUser
} from '../model/WeiboModels';
import { SocialTextParser } from './SocialTextParser';

interface ApiCardGroup {
  mblog?: ApiStatus;
  user?: ApiUser;
  card_group?: ApiCardGroup[];
}

interface ApiPageInfoContainer {
  page?: number;
  total?: number;
}

interface ApiCardListInfo {
  since_id?: string | number;
  total?: number;
}

interface ApiData {
  cardlistInfo?: ApiCardListInfo;
  statuses?: ApiStatus[];
  cards?: ApiCardGroup[];
  data?: ApiStatus[];
  max_id?: number | string;
  max_id_str?: string;
  userInfo?: ApiUser;
  pageInfo?: ApiPageInfoContainer;
  login?: boolean;
  uid?: string | number;
  users?: ApiUser[];
  list?: ApiStatus[];
  realtime?: ApiHotTopic[];
  user?: ApiUser;
  status?: ApiStatus;
  location?: string;
  verified_reason?: string;
  ip_location?: string;
  birthday?: string;
  created_at?: string;
}

interface ApiEnvelope {
  ok?: number | string;
  msg?: string;
  message?: string;
  login?: boolean;
  uid?: string | number;
  data?: ApiData;
  statuses?: ApiStatus[];
  users?: ApiUser[];
  max_id?: number | string;
  max_id_str?: string;
}

interface ApiStatusArrayEnvelope {
  data?: ApiStatus[];
  max_id?: number | string;
  max_id_str?: string;
}

interface ApiHotTopic {
  word?: string;
  num?: number;
  icon_desc?: string;
  rank?: number;
}

interface ApiStatusEnvelope {
  data?: ApiStatus;
}

interface ApiLongTextEnvelope {
  data?: ApiLongTextData;
}

export class WeiboParser {
  static parseSession(content: string): SessionInfo {
    const envelope: ApiEnvelope = WeiboJson.parse<ApiEnvelope>(content);
    const rawUserId: string | number = envelope.uid ?? envelope.data?.uid ?? '';
    const userId: string = WeiboJson.id(rawUserId);
    const login: boolean | undefined = envelope.login ?? envelope.data?.login;
    if (typeof login !== 'boolean' || (login && userId.length === 0)) {
      throw new Error('session identity missing');
    }
    return new SessionInfo(login, login ? userId : '');
  }
  static parsePosts(content: string, currentPage: number): PageResult<WeiboPost> {
    const envelope: ApiEnvelope = WeiboJson.parse<ApiEnvelope>(content);
    const arrayEnvelope: ApiStatusArrayEnvelope = envelope as ApiStatusArrayEnvelope;
    if (!Array.isArray(envelope.data?.statuses) && !Array.isArray(envelope.statuses) &&
      !Array.isArray(envelope.data?.data) && !Array.isArray(envelope.data?.list) &&
      !Array.isArray(envelope.data?.cards) && !Array.isArray(arrayEnvelope.data)) {
      throw new Error('post list missing');
    }
    const rawItems: ApiStatus[] = [];
    if (envelope.data?.statuses) {
      rawItems.push(...envelope.data.statuses);
    } else if (envelope.statuses) {
      rawItems.push(...envelope.statuses);
    } else if (envelope.data?.data) {
      rawItems.push(...envelope.data.data);
    } else if (envelope.data?.list) {
      rawItems.push(...envelope.data.list);
    } else if (arrayEnvelope.data instanceof Array) {
      arrayEnvelope.data.forEach((item: ApiStatus) => rawItems.push(item));
    }
    WeiboParser.collectCardPosts(envelope.data?.cards ?? [], rawItems);
    const posts: WeiboPost[] = WeiboParser.deduplicate(
      rawItems.map((item: ApiStatus) => WeiboPostParser.toPost(item)));
    if (rawItems.length > 0 && posts.length === 0) { throw new Error('post identities missing'); }
    const cursor: string = WeiboJson.id(envelope.data?.cardlistInfo?.since_id) || (envelope.data?.max_id_str ?? arrayEnvelope.max_id_str ??
      (envelope.data?.max_id?.toString() ?? arrayEnvelope.max_id?.toString() ?? ''));
    const total: number = envelope.data?.cardlistInfo?.total ?? envelope.data?.pageInfo?.total ?? 0;
    const hasMore: boolean = cursor !== '0' && (cursor.length > 0 ||
      posts.length > 0 && (total === 0 || currentPage * 10 < total));
    return new PageResult<WeiboPost>(posts, cursor, hasMore);
  }

  static parseFavorites(content: string, _currentPage: number): PageResult<WeiboPost> {
    const envelope: ApiStatusArrayEnvelope = WeiboJson.parse<ApiStatusArrayEnvelope>(content);
    if (!Array.isArray(envelope.data)) { throw new Error('Invalid favorites page'); }
    if (envelope.data.some((item: ApiStatus): boolean => item === null || typeof item !== 'object' ||
      WeiboJson.id(item.idstr ?? item.id).length === 0 ||
      (!item.user && !WeiboParser.favoriteUnavailable(item)))) {
      throw new Error('Invalid favorite post');
    }
    // Deleted favorites are server tombstones, not complete posts: do not parse their stale media/author fields.
    const posts: WeiboPost[] = WeiboParser.deduplicate(envelope.data.map((item: ApiStatus): WeiboPost => {
      const post: WeiboPost = WeiboParser.favoriteUnavailable(item) ? new WeiboPost() : WeiboPostParser.toPost(item);
      post.id = WeiboJson.id(item.idstr ?? item.id);
      post.unavailable = WeiboParser.favoriteUnavailable(item);
      post.favorited = true;
      if (post.interactionFields !== undefined) { post.interactionFields.favorited = true; }
      return post;
    }));
    const cursor: string = envelope.max_id_str ?? envelope.max_id?.toString() ?? '';
    // The observed root count is not a verified total; a short page may still have a following page.
    return new PageResult<WeiboPost>(posts, cursor, cursor !== '0' && (cursor.length > 0 || posts.length > 0));
  }

  private static favoriteUnavailable(item: ApiStatus): boolean {
    return item.deleted === '1' || item.deleted === 1 || item.deleted === true;
  }

  static parseFollowingPosts(content: string): PageResult<WeiboPost> {
    const page: PageResult<WeiboPost> = WeiboParser.parsePosts(content, 1);
    const hasMore: boolean = page.nextCursor.length > 0 && page.nextCursor !== '0';
    return new PageResult<WeiboPost>(page.items, hasMore ? page.nextCursor : '', hasMore);
  }

  static parsePost(content: string): WeiboPost {
    const status: ApiStatus = WeiboJson.parse<ApiStatus>(content);
    const envelope: ApiStatusEnvelope = status as ApiStatusEnvelope;
    const emptyStatus: ApiStatus = {};
    const post: WeiboPost = WeiboPostParser.toPost(status.idstr || status.id ? status : envelope.data ?? emptyStatus);
    if (post.id.length === 0) { throw new Error('post ID missing'); }
    return post;
  }

  static parseLongText(content: string): string {
    return WeiboParser.parseLongTextContent(content).text;
  }

  static parseLongTextContent(content: string): SocialTextContent {
    const envelope: ApiLongTextEnvelope = WeiboJson.parse<ApiLongTextEnvelope>(content);
    if (typeof envelope.data?.longTextContent !== 'string') { throw new Error('long text missing'); }
    const htmlText: string = envelope.data?.longTextContent ?? '';
    return SocialTextParser.parse('', htmlText);
  }

  static parseEmbeddedLongTextContent(content: string, postId: string): SocialTextContent {
    const directStatus: ApiStatus = WeiboJson.parse<ApiStatus>(content);
    const envelope: ApiStatusEnvelope = directStatus as ApiStatusEnvelope;
    const emptyStatus: ApiStatus = {};
    const rootStatus: ApiStatus = directStatus.idstr || directStatus.id ? directStatus :
      (envelope.data ?? emptyStatus);
    return SocialTextParser.parse('', WeiboPostParser.embeddedLongText(rootStatus, postId));
  }

  static parseComments(content: string): PageResult<WeiboComment> {
    return WeiboCommentParser.parseComments(content);
  }

  static parseCommentReplies(content: string): PageResult<WeiboComment> {
    return WeiboCommentParser.parseCommentReplies(content);
  }

  static parseBasicComments(content: string, currentPage: number): PageResult<WeiboComment> {
    return WeiboCommentParser.parseBasicComments(content, currentPage);
  }

  static parseSearchUsers(content: string): PageResult<WeiboUser> {
    const envelope: ApiEnvelope = WeiboJson.parse<ApiEnvelope>(content);
    if (!Array.isArray(envelope.data?.cards) && !Array.isArray(envelope.data?.users)) {
      throw new Error('Invalid user search page');
    }
    const users: ApiUser[] = (envelope.data?.users ?? []).slice();
    WeiboParser.collectSearchUsers(envelope.data?.cards ?? [], users, 0);
    const items: WeiboUser[] = users.map((user: ApiUser): WeiboUser => WeiboUserParser.toUser(user))
      .filter((user: WeiboUser): boolean => user.id.length > 0);
    if (users.length > 0 && items.length === 0) { throw new Error('search user identities missing'); }
    return new PageResult<WeiboUser>(items, '', items.length > 0);
  }
  private static collectSearchUsers(cards: ApiCardGroup[], users: ApiUser[], depth: number): void {
    if (depth > 8) { return; }
    cards.forEach((card: ApiCardGroup): void => {
      if (card.user !== undefined) { users.push(card.user); }
      WeiboParser.collectSearchUsers(card.card_group ?? [], users, depth + 1);
    });
  }

  static parseUsers(content: string, currentPage: number): PageResult<WeiboUser> {
    const envelope: ApiEnvelope = WeiboJson.parse<ApiEnvelope>(content);
    if (!Array.isArray(envelope.users) && !Array.isArray(envelope.data?.users)) {
      throw new Error('user list missing');
    }
    const users: ApiUser[] = envelope.users ?? envelope.data?.users ?? [];
    const items: WeiboUser[] = users.map((item: ApiUser): WeiboUser => WeiboUserParser.toUser(item))
      .filter((item: WeiboUser): boolean => item.id.length > 0);
    if (users.length > 0 && items.length === 0) { throw new Error('user identities missing'); }
    return new PageResult<WeiboUser>(items, '', users.length >= 20);
  }

  static parseHotTopics(content: string): WeiboHotTopic[] {
    const envelope: ApiEnvelope = WeiboJson.parse<ApiEnvelope>(content);
    if (!Array.isArray(envelope.data?.realtime)) { throw new Error('hot topic list missing'); }
    const raw: ApiHotTopic[] = envelope.data?.realtime ?? [];
    const topics: WeiboHotTopic[] = [];
    raw.forEach((item: ApiHotTopic, index: number) => {
      if ((item.word ?? '').length > 0) {
        const topic: WeiboHotTopic = new WeiboHotTopic();
        topic.word = item.word ?? '';
        topic.heat = item.num ?? 0;
        topic.label = item.icon_desc ?? '';
        topic.rank = item.rank ?? index + 1;
        topics.push(topic);
      }
    });
    if (raw.length > 0 && topics.length === 0) { throw new Error('hot topic identities missing'); }
    return topics;
  }

  static parseCreatedPost(content: string): WeiboPost {
    const envelope: ApiEnvelope = WeiboJson.parse<ApiEnvelope>(content);
    const directEnvelope: ApiStatusEnvelope = envelope as ApiStatusEnvelope;
    const empty: ApiStatus = {};
    let status: ApiStatus = envelope.data?.status ?? empty;
    const statuses: ApiStatus[] = envelope.data?.statuses ?? [];
    const data: ApiStatus[] = envelope.data?.data ?? [];
    if (!status.idstr && !status.id && statuses.length > 0) {
      status = statuses[0];
    }
    if (!status.idstr && !status.id && data.length > 0) {
      status = data[0];
    }
    if (!status.idstr && !status.id && (directEnvelope.data?.id || directEnvelope.data?.idstr)) {
      status = directEnvelope.data ?? empty;
    }
    return WeiboPostParser.toPost(status);
  }

  static parseCreatedComment(content: string): WeiboComment {
    return WeiboCommentParser.parseCreatedComment(content);
  }

  static mergeUserDetail(user: WeiboUser, content: string): WeiboUser {
    const envelope: ApiEnvelope = WeiboJson.parse<ApiEnvelope>(content);
    const nested: ApiUser = envelope.data?.user ?? envelope.data?.userInfo ?? {};
    const detail: ApiUser = {
      location: nested.location ?? envelope.data?.location,
      verified_reason: nested.verified_reason ?? envelope.data?.verified_reason,
      ip_location: nested.ip_location ?? envelope.data?.ip_location,
      birthday: nested.birthday ?? envelope.data?.birthday,
      created_at: nested.created_at ?? envelope.data?.created_at
    };
    user.location = detail.location ?? user.location;
    user.verifiedReason = detail.verified_reason ?? user.verifiedReason;
    user.ipLocation = detail.ip_location ?? user.ipLocation;
    user.birthday = detail.birthday ?? user.birthday;
    user.joinedAt = detail.created_at ?? user.joinedAt;
    return user;
  }

  static parseUser(content: string): WeiboUser {
    const envelope: ApiEnvelope = WeiboJson.parse<ApiEnvelope>(content);
    const emptyUser: ApiUser = {};
    const user: WeiboUser = WeiboUserParser.toUser(envelope.data?.userInfo ?? emptyUser);
    return user;
  }

  static isSuccessfulMutation(content: string): boolean {
    const envelope: ApiEnvelope = WeiboJson.parse<ApiEnvelope>(content);
    return envelope.ok === 1 || envelope.ok === '1';
  }

  private static collectCardPosts(cards: ApiCardGroup[], target: ApiStatus[], depth: number = 0): void {
    if (depth >= 8) { return; }
    cards.forEach((card: ApiCardGroup) => {
      if (card.mblog) {
        target.push(card.mblog);
      }
      if (card.card_group) {
        WeiboParser.collectCardPosts(card.card_group, target, depth + 1);
      }
    });
  }

  private static deduplicate(posts: WeiboPost[]): WeiboPost[] {
    const result: WeiboPost[] = [];
    const ids: Set<string> = new Set<string>();
    posts.forEach((post: WeiboPost) => {
      if (post.id.length > 0 && !ids.has(post.id)) {
        ids.add(post.id);
        result.push(post);
      }
    });
    return result;
  }
}
