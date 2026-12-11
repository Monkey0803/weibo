import { CommentFlowCursor } from './CommentFlowCursor';
import { WeiboJson } from './WeiboJson';
import { CommentReplyCursor } from './CommentReplyCursor';
import { MediaUrlPolicy } from './MediaUrlPolicy';
import {
  PageResult,
  SessionInfo,
  SocialTextContent,
  WeiboComment,
  WeiboHotTopic,
  WeiboLiveState,
  WeiboMedia,
  WeiboPicture,
  WeiboMediaKind,
  WeiboPost,
  PostInteractionFields,
  WeiboUser
} from '../model/WeiboModels';
import { SocialTextParser } from './SocialTextParser';

interface ApiUrls {
  mp4_720p_mp4?: string;
  mp4_hd_mp4?: string;
  mp4_ld_mp4?: string;
  stream_url_hd?: string;
  stream_url?: string;
  is_living?: boolean;
  live_status?: string | number;
  live_id?: string;
  h5_url?: string;
}

interface ApiPageInfo {
  media_info?: ApiUrls;
  page_pic?: ApiPicture;
  type?: string;
  object_type?: string | number;
  page_url?: string;
  page_title?: string;
  content1?: string;
  content2?: string;
  object_id?: string;
}

interface ApiPicture {
  url?: string;
  large?: ApiPicture;
  original?: ApiPicture;
  thumbnail?: ApiPicture;
  pid?: string;
  width?: number;
  height?: number;
  type?: string;
}

interface ApiUser {
  id?: number | string;
  idstr?: string;
  screen_name?: string;
  profile_image_url?: string;
  avatar_hd?: string;
  description?: string;
  followers_count?: number | string;
  follow_count?: number | string;
  friends_count?: number | string;
  statuses_count?: number | string;
  verified?: boolean;
  following?: boolean;
  follow_me?: boolean;
  location?: string;
  verified_reason?: string;
  ip_location?: string;
  birthday?: string;
  created_at?: string;
}

interface ApiStatus {
  id?: number | string;
  idstr?: string;
  mid?: string;
  text?: string;
  text_raw?: string;
  created_at?: string;
  source?: string;
  reposts_count?: number;
  comments_count?: number;
  attitudes_count?: number;
  liked?: boolean;
  favorited?: boolean;
  isLongText?: boolean;
  textLength?: number;
  longText?: ApiLongTextData;
  user?: ApiUser;
  pics?: ApiPicture[];
  pic_ids?: string[];
  page_info?: ApiPageInfo;
  retweeted_status?: ApiStatus;
}

interface ApiComment {
  id?: number | string;
  idstr?: string;
  text?: string;
  text_raw?: string;
  created_at?: string;
  like_counts?: number;
  like_count?: number;
  total_number?: number;
  comment?: ApiComment[] | boolean;
  comments?: ApiComment[] | boolean;
  user?: ApiUser;
}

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
  comments?: ApiComment[];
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
  comment?: ApiComment;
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

interface ApiLongTextData {
  longTextContent?: string;
}

interface ApiLongTextEnvelope {
  data?: ApiLongTextData;
}

interface ApiCommentData {
  data?: ApiComment[];
  comments?: ApiComment[];
  comment?: ApiComment;
  max_id?: number | string;
  max_id_str?: string;
  max_id_type?: number | string;
}

interface ApiReplyEnvelope {
  data?: ApiCommentData | ApiComment[];
  max_id?: number | string;
  max_id_str?: string;
  max_id_type?: number | string;
}

interface ApiCommentEnvelope {
  data?: ApiCommentData;
}

interface ApiDirectCommentEnvelope {
  data?: ApiComment;
}

interface ApiBasicCommentEnvelope {
  data?: ApiComment[];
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
      rawItems.map((item: ApiStatus) => WeiboParser.toPost(item)));
    if (rawItems.length > 0 && posts.length === 0) { throw new Error('post identities missing'); }
    const cursor: string = WeiboJson.id(envelope.data?.cardlistInfo?.since_id) || (envelope.data?.max_id_str ?? arrayEnvelope.max_id_str ??
      (envelope.data?.max_id?.toString() ?? arrayEnvelope.max_id?.toString() ?? ''));
    const total: number = envelope.data?.cardlistInfo?.total ?? envelope.data?.pageInfo?.total ?? 0;
    const hasMore: boolean = cursor !== '0' && (cursor.length > 0 ||
      posts.length > 0 && (total === 0 || currentPage * 10 < total));
    return new PageResult<WeiboPost>(posts, cursor, hasMore);
  }

  static parseFavorites(content: string, currentPage: number): PageResult<WeiboPost> {
    const envelope: ApiStatusArrayEnvelope = WeiboJson.parse<ApiStatusArrayEnvelope>(content);
    if (!Array.isArray(envelope.data)) { throw new Error('Invalid favorites page'); }
    if (envelope.data.some((item: ApiStatus): boolean => !item.id || !item.user)) {
      throw new Error('Invalid favorite post');
    }
    const page: PageResult<WeiboPost> = WeiboParser.parsePosts(content, currentPage);
    page.items.forEach((post: WeiboPost): void => {
      post.favorited = true;
      if (post.interactionFields !== undefined) { post.interactionFields.favorited = true; }
    });
    return page;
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
    const post: WeiboPost = WeiboParser.toPost(status.idstr || status.id ? status : envelope.data ?? emptyStatus);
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
    return SocialTextParser.parse('', WeiboParser.embeddedLongText(rootStatus, postId));
  }

  static parseComments(content: string): PageResult<WeiboComment> {
    const envelope: ApiCommentEnvelope = WeiboJson.parse<ApiCommentEnvelope>(content);
    if (!Array.isArray(envelope.data?.comments) && !Array.isArray(envelope.data?.data)) {
      throw new Error('comment list missing');
    }
    const comments: ApiComment[] = envelope.data?.comments ?? envelope.data?.data ?? [];
    const items: WeiboComment[] = comments.map((item: ApiComment): WeiboComment => WeiboParser.toComment(item))
      .filter((item: WeiboComment): boolean => item.id.length > 0);
    if (comments.length > 0 && items.length === 0) { throw new Error('comment identities missing'); }
    const id: string = WeiboJson.id(envelope.data?.max_id_str ?? envelope.data?.max_id);
    const cursor: string = CommentFlowCursor.encode(id, (envelope.data?.max_id_type ?? 0).toString());
    return new PageResult<WeiboComment>(items, cursor, cursor.length > 0);
  }

  static parseCommentReplies(content: string): PageResult<WeiboComment> {
    const envelope: ApiReplyEnvelope = WeiboJson.parse<ApiReplyEnvelope>(content);
    const payload: ApiCommentData | ApiComment[] | undefined = envelope.data;
    let comments: ApiComment[];
    let cursor: string;
    let cursorType: string;
    if (Array.isArray(payload)) {
      comments = payload;
      cursor = WeiboJson.id(envelope.max_id_str ?? envelope.max_id);
      cursorType = (envelope.max_id_type ?? 0).toString();
    } else if (payload !== undefined && (Array.isArray(payload.data) || Array.isArray(payload.comments))) {
      comments = payload.data ?? payload.comments ?? [];
      cursor = WeiboJson.id(payload.max_id_str ?? payload.max_id ?? envelope.max_id_str ?? envelope.max_id);
      cursorType = (payload.max_id_type ?? envelope.max_id_type ?? 0).toString();
    } else {
      throw new Error('missing reply list');
    }
    const items: WeiboComment[] = comments.map((item: ApiComment): WeiboComment => WeiboParser.toComment(item))
      .filter((item: WeiboComment): boolean => item.id.length > 0);
    if (comments.length > 0 && items.length === 0) { throw new Error('missing reply identities'); }
    const next: string = CommentReplyCursor.encode(cursor, cursorType);
    return new PageResult<WeiboComment>(items, next, next.length > 0);
  }

  static parseBasicComments(content: string, currentPage: number): PageResult<WeiboComment> {
    const directEnvelope: ApiBasicCommentEnvelope = WeiboJson.parse<ApiBasicCommentEnvelope>(content);
    const nestedEnvelope: ApiCommentEnvelope = directEnvelope as ApiCommentEnvelope;
    let comments: ApiComment[] = [];
    if (Array.isArray(directEnvelope.data)) {
      comments = directEnvelope.data;
    } else if (Array.isArray(nestedEnvelope.data?.data) || Array.isArray(nestedEnvelope.data?.comments)) {
      comments = nestedEnvelope.data?.data ?? nestedEnvelope.data?.comments ?? [];
    } else {
      throw new Error('basic comment list missing');
    }
    const items: WeiboComment[] = comments.map((item: ApiComment): WeiboComment => WeiboParser.toComment(item))
      .filter((item: WeiboComment): boolean => item.id.length > 0);
    const hasMore: boolean = comments.length > 0;
    const nextPage: string = hasMore ? (currentPage + 1).toString() : '';
    return new PageResult<WeiboComment>(items, nextPage, hasMore);
  }

  static parseSearchUsers(content: string): PageResult<WeiboUser> {
    const envelope: ApiEnvelope = WeiboJson.parse<ApiEnvelope>(content);
    if (!Array.isArray(envelope.data?.cards) && !Array.isArray(envelope.data?.users)) {
      throw new Error('Invalid user search page');
    }
    const users: ApiUser[] = (envelope.data?.users ?? []).slice();
    WeiboParser.collectSearchUsers(envelope.data?.cards ?? [], users, 0);
    const items: WeiboUser[] = users.map((user: ApiUser): WeiboUser => WeiboParser.toUser(user))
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
    const items: WeiboUser[] = users.map((item: ApiUser): WeiboUser => WeiboParser.toUser(item))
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
    if (!status.id && statuses.length > 0) {
      status = statuses[0];
    }
    if (!status.id && data.length > 0) {
      status = data[0];
    }
    if (!status.id && (directEnvelope.data?.id || directEnvelope.data?.idstr)) {
      status = directEnvelope.data ?? empty;
    }
    return WeiboParser.toPost(status);
  }

  static parseCreatedComment(content: string): WeiboComment {
    const envelope: ApiCommentEnvelope = WeiboJson.parse<ApiCommentEnvelope>(content);
    const directEnvelope: ApiDirectCommentEnvelope = envelope as ApiDirectCommentEnvelope;
    const empty: ApiComment = {};
    let comment: ApiComment = envelope.data?.comment ?? empty;
    const comments: ApiComment[] = envelope.data?.comments ?? [];
    const data: ApiComment[] = envelope.data?.data ?? [];
    if (!comment.id && comments.length > 0) {
      comment = comments[0];
    }
    if (!comment.id && data.length > 0) {
      comment = data[0];
    }
    if (!comment.id && (directEnvelope.data?.id || directEnvelope.data?.idstr)) {
      comment = directEnvelope.data ?? empty;
    }
    return WeiboParser.toComment(comment);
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
    const user: WeiboUser = WeiboParser.toUser(envelope.data?.userInfo ?? emptyUser);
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

  private static toPost(raw: ApiStatus, depth: number = 0): WeiboPost {
    const post: WeiboPost = new WeiboPost();
    post.id = WeiboJson.id(raw.idstr ?? raw.id);
    post.mid = raw.mid ?? post.id;
    const emptyUser: ApiUser = {};
    post.user = WeiboParser.toUser(raw.user ?? emptyUser);
    const postContent: SocialTextContent = SocialTextParser.parse(raw.text_raw ?? '', raw.text ?? '');
    post.text = postContent.text;
    post.textEntities = postContent.entities;
    post.createdAt = raw.created_at ?? '';
    post.source = WeiboParser.cleanText(raw.source ?? '');
    const fields: PostInteractionFields = new PostInteractionFields();
    fields.repostsCount = raw.reposts_count !== undefined;
    fields.commentsCount = raw.comments_count !== undefined;
    fields.likesCount = raw.attitudes_count !== undefined;
    fields.liked = raw.liked !== undefined;
    fields.favorited = raw.favorited !== undefined;
    post.interactionFields = fields;
    post.repostsCount = raw.reposts_count ?? 0;
    post.commentsCount = raw.comments_count ?? 0;
    post.likesCount = raw.attitudes_count ?? 0;
    post.liked = raw.liked ?? false;
    post.favorited = raw.favorited ?? false;
    post.isLongText = raw.isLongText === true ||
      WeiboParser.hasFullTextAnchor(raw.text ?? '', post.id) ||
      WeiboParser.hasTruncatedText(raw.textLength ?? 0, post.text.length);
    post.media = WeiboParser.toMedia(raw);
    if (raw.retweeted_status && depth < 8) {
      post.repost = WeiboParser.toPost(raw.retweeted_status, depth + 1);
    }
    return post;
  }

  private static hasFullTextAnchor(htmlText: string, postId: string): boolean {
    if (htmlText.length === 0 || postId.length === 0) {
      return false;
    }
    const anchorPattern: RegExp = /<a\b[^>]*href\s*=\s*(?:"([^"]*)"|'([^']*)')[^>]*>([\s\S]*?)<\/a>/gi;
    let match: RegExpExecArray | null = anchorPattern.exec(htmlText);
    while (match !== null) {
      const href: string = (match[1] ?? match[2] ?? '').replace(/&amp;/gi, '&');
      const label: string = WeiboParser.cleanText(match[3] ?? '').trim();
      const statusPath: string = '/status/' + postId;
      const detailPath: string = '/detail/' + postId;
      if ((label === '全文' || label === '查看全文') &&
        (href.indexOf(statusPath) >= 0 || href.indexOf(detailPath) >= 0)) {
        return true;
      }
      match = anchorPattern.exec(htmlText);
    }
    return false;
  }

  private static hasTruncatedText(textLength: number, displayLength: number): boolean {
    return textLength > 280 && textLength > displayLength * 2 + 20;
  }

  private static embeddedLongText(raw: ApiStatus, postId: string, depth: number = 0): string {
    if (depth >= 8) { return ''; }
    const currentId: string = WeiboJson.id(raw.idstr ?? raw.id);
    if (currentId === postId) {
      return raw.longText?.longTextContent ?? '';
    }
    if (raw.retweeted_status) {
      return WeiboParser.embeddedLongText(raw.retweeted_status, postId, depth + 1);
    }
    return '';
  }

  /** 移动接口可能返回带万/亿单位的字符串，先归一化再交给计数格式化器。 */
  private static userCount(raw: number | string | undefined): number {
    if (typeof raw === 'number') {
      return Number.isFinite(raw) ? Math.max(0, Math.floor(raw)) : 0;
    }
    if (typeof raw !== 'string') {
      return 0;
    }
    const match: RegExpExecArray | null = /^(\d+(?:\.\d+)?)\s*([万亿]?)$/.exec(raw.trim().replace(/[,，]/g, ''));
    if (match === null) {
      return 0;
    }
    const multiplier: number = match[2] === '亿' ? 100000000 : (match[2] === '万' ? 10000 : 1);
    const count: number = Number(match[1]) * multiplier;
    return Number.isFinite(count) ? Math.max(0, Math.round(count)) : 0;
  }

  private static toUser(raw: ApiUser): WeiboUser {
    const user: WeiboUser = new WeiboUser();
    user.id = WeiboJson.id(raw.idstr ?? raw.id);
    user.name = raw.screen_name ?? '';
    user.avatarUrl = MediaUrlPolicy.first([raw.avatar_hd ?? '', raw.profile_image_url ?? '']);
    const description: SocialTextContent = SocialTextParser.parse(raw.description ?? '');
    user.description = description.text;
    user.descriptionEntities = description.entities;
    user.followersCount = WeiboParser.userCount(raw.followers_count);
    user.followingCount = WeiboParser.userCount(raw.follow_count ?? raw.friends_count);
    user.statusesCount = WeiboParser.userCount(raw.statuses_count);
    user.verified = raw.verified ?? false;
    user.following = raw.following ?? false;
    user.followedBy = raw.follow_me ?? false;
    user.location = raw.location ?? '';
    user.verifiedReason = raw.verified_reason ?? '';
    user.ipLocation = raw.ip_location ?? '';
    user.birthday = raw.birthday ?? '';
    user.joinedAt = raw.created_at ?? '';
    return user;
  }

  private static toMedia(raw: ApiStatus): WeiboMedia {
    const media: WeiboMedia = new WeiboMedia();
    const pictures: ApiPicture[] = raw.pics ?? [];
    pictures.forEach((picture: ApiPicture) => {
      const item = new WeiboPicture();
      item.thumbnailUrl = MediaUrlPolicy.first([picture.thumbnail?.url ?? '', picture.url ?? '', picture.large?.url ?? '']);
      item.screenUrl = MediaUrlPolicy.first([picture.large?.url ?? '', picture.url ?? '', picture.thumbnail?.url ?? '']);
      item.originalUrl = MediaUrlPolicy.https(picture.original?.url ?? '');
      item.id = picture.pid ?? item.highestUrl();
      item.pixelWidth = Math.max(0, picture.original?.width ?? picture.large?.width ?? picture.width ?? 0);
      item.pixelHeight = Math.max(0, picture.original?.height ?? picture.large?.height ?? picture.height ?? 0);
      item.format = picture.type ?? '';
      const url: string = item.highestUrl();
      if (url.length > 0) {
        media.imageUrls.push(url);
        media.pictures.push(item);
      }
    });
    const info: ApiUrls | undefined = raw.page_info?.media_info;
    media.videoUrl = [info?.mp4_720p_mp4 ?? '', info?.stream_url_hd ?? '', info?.mp4_hd_mp4 ?? '',
      info?.stream_url ?? '', info?.mp4_ld_mp4 ?? ''].map((candidate: string): string => MediaUrlPolicy.https(candidate))
      .find((candidate: string): boolean => candidate.length > 0) ?? '';
    media.videoPosterUrl = MediaUrlPolicy.https(raw.page_info?.page_pic?.url ?? '');
    media.pageTitle = raw.page_info?.page_title ?? raw.page_info?.content1 ?? '';
    if (WeiboParser.isLivePage(raw.page_info)) {
      media.kind = WeiboMediaKind.LIVE;
      media.liveState = WeiboParser.liveState(info);
      media.pageUrl = WeiboParser.livePageUrl(raw.page_info);
    } else if (media.videoUrl.length > 0) {
      media.kind = WeiboMediaKind.VIDEO;
      media.videoId = raw.page_info?.object_id ?? '';
      media.videoPostId = raw.idstr ?? raw.mid ?? '';
      media.pageUrl = WeiboParser.httpUrl(raw.page_info?.page_url ?? '');
    } else if (media.imageUrls.length > 0) {
      media.kind = WeiboMediaKind.IMAGE;
    }
    return media;
  }

  private static httpUrl(value: string): string {
    return MediaUrlPolicy.https(value);
  }

  private static officialWeiboHttpsUrl(value: string): string {
    const pattern: RegExp = /^https:\/\/([a-z0-9-]+\.)*(weibo\.com|weibo\.cn)(:443)?([\/?#]|$)/i;
    return pattern.test(value) ? value : '';
  }

  private static livePageUrl(pageInfo: ApiPageInfo | undefined): string {
    if (pageInfo === undefined) {
      return '';
    }
    const info: ApiUrls | undefined = pageInfo.media_info;
    const h5Url: string = WeiboParser.officialWeiboHttpsUrl(info?.h5_url ?? '');
    if (h5Url.length > 0) {
      return h5Url;
    }
    const pageUrl: string = WeiboParser.officialWeiboHttpsUrl(pageInfo.page_url ?? '');
    const normalizedPageUrl: string = pageUrl.toLowerCase();
    if (normalizedPageUrl.includes('/l/wblive/') || normalizedPageUrl.includes('/live/')) {
      return pageUrl;
    }
    const liveId: string = info?.live_id ?? pageInfo.object_id ?? '';
    if (liveId.length > 0) {
      const encodedId: string = encodeURIComponent(liveId).replace('%3A', ':');
      return 'https://weibo.com/l/wblive/m/show/' + encodedId;
    }
    return pageUrl;
  }

  private static isLivePage(pageInfo: ApiPageInfo | undefined): boolean {
    if (pageInfo === undefined) {
      return false;
    }
    const type: string = (pageInfo.type ?? '').toLowerCase();
    const objectType: string = (pageInfo.object_type ?? '').toString().toLowerCase();
    const pageUrl: string = (pageInfo.page_url ?? '').toLowerCase();
    const info: ApiUrls | undefined = pageInfo.media_info;
    return type === 'live' || objectType === 'live' || objectType === 'wblive' || objectType === 'chatroom' ||
      pageUrl.includes('/l/wblive/') || pageUrl.includes('/live/') ||
      info?.is_living !== undefined || info?.live_status !== undefined;
  }

  private static liveState(info: ApiUrls | undefined): WeiboLiveState {
    if (info?.is_living === true) {
      return WeiboLiveState.ACTIVE;
    }
    if (info?.is_living === false) {
      return WeiboLiveState.ENDED;
    }
    const status: string = info?.live_status?.toString().toLowerCase() ?? '';
    if (status === '1' || status === 'live' || status === 'living' || status === 'active') {
      return WeiboLiveState.ACTIVE;
    }
    if (status === '0' || status === '3' || status === 'ended' || status === 'replay' || status === 'offline') {
      return WeiboLiveState.ENDED;
    }
    return WeiboLiveState.UNKNOWN;
  }

  private static toComment(raw: ApiComment, depth: number = 0): WeiboComment {
    const comment: WeiboComment = new WeiboComment();
    comment.id = WeiboJson.id(raw.idstr ?? raw.id);
    const emptyUser: ApiUser = {};
    comment.user = WeiboParser.toUser(raw.user ?? emptyUser);
    const commentContent: SocialTextContent = SocialTextParser.parse(raw.text_raw ?? '', raw.text ?? '');
    comment.text = commentContent.text;
    comment.textEntities = commentContent.entities;
    comment.createdAt = raw.created_at ?? '';
    comment.likesCount = raw.like_counts ?? raw.like_count ?? 0;
    const replies: ApiComment[] = WeiboParser.childComments(raw);
    comment.replyCount = raw.total_number ?? replies.length;
    comment.replies = depth < 8 ? replies.map((item: ApiComment): WeiboComment => WeiboParser.toComment(item, depth + 1))
      .filter((item: WeiboComment): boolean => item.id.length > 0) : [];
    return comment;
  }

  private static childComments(raw: ApiComment): ApiComment[] {
    if (raw.comments instanceof Array) {
      return raw.comments;
    }
    if (raw.comment instanceof Array) {
      return raw.comment;
    }
    return [];
  }

  private static cleanText(value: string): string {
    return SocialTextParser.clean(value);
  }
}
