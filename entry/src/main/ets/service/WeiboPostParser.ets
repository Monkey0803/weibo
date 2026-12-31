import { ApiUser, WeiboUserParser } from './WeiboUserParser';
import { WeiboJson } from './WeiboJson';
import { SocialTextParser } from './SocialTextParser';
import { MediaUrlPolicy } from './MediaUrlPolicy';
import { normalizeVideoDurationSeconds } from './VideoPlaybackPolicy';
import { SocialTextContent, WeiboLiveState, WeiboMedia, WeiboMediaKind, WeiboPicture,
  WeiboPost, PostInteractionFields } from '../model/WeiboModels';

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
  duration?: number | string;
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
  duration?: number | string;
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

export interface ApiStatus {
  deleted?: string | number | boolean;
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

export interface ApiLongTextData {
  longTextContent?: string;
}

export class WeiboPostParser {
  static toPost(raw: ApiStatus, depth: number = 0): WeiboPost {
    const post: WeiboPost = new WeiboPost();
    post.id = WeiboJson.id(raw.idstr ?? raw.id);
    post.mid = raw.mid ?? post.id;
    const emptyUser: ApiUser = {};
    post.user = WeiboUserParser.toUser(raw.user ?? emptyUser);
    const postContent: SocialTextContent = SocialTextParser.parse(raw.text_raw ?? '', raw.text ?? '');
    post.text = postContent.text;
    post.textEntities = postContent.entities;
    post.createdAt = raw.created_at ?? '';
    post.source = SocialTextParser.clean(raw.source ?? '');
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
      WeiboPostParser.hasFullTextAnchor(raw.text ?? '', post.id) ||
      WeiboPostParser.hasTruncatedText(raw.textLength ?? 0, post.text.length);
    post.media = WeiboPostParser.toMedia(raw);
    if (raw.retweeted_status && depth < 8) {
      post.repost = WeiboPostParser.toPost(raw.retweeted_status, depth + 1);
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
      const label: string = SocialTextParser.clean(match[3] ?? '').trim();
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

  static embeddedLongText(raw: ApiStatus, postId: string, depth: number = 0): string {
    if (depth >= 8) { return ''; }
    const currentId: string = WeiboJson.id(raw.idstr ?? raw.id);
    if (currentId === postId) {
      return raw.longText?.longTextContent ?? '';
    }
    if (raw.retweeted_status) {
      return WeiboPostParser.embeddedLongText(raw.retweeted_status, postId, depth + 1);
    }
    return '';
  }

  /** 移动接口可能返回带万/亿单位的字符串，先归一化再交给计数格式化器。 */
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
    if (WeiboPostParser.isLivePage(raw.page_info)) {
      media.kind = WeiboMediaKind.LIVE;
      media.liveState = WeiboPostParser.liveState(info);
      media.pageUrl = WeiboPostParser.livePageUrl(raw.page_info);
    } else if (media.videoUrl.length > 0) {
      media.kind = WeiboMediaKind.VIDEO;
      media.videoId = raw.page_info?.object_id ?? '';
      media.videoPostId = raw.idstr ?? raw.mid ?? '';
      media.pageUrl = WeiboPostParser.httpUrl(raw.page_info?.page_url ?? '');
      media.videoDurationSeconds = normalizeVideoDurationSeconds(info?.duration ?? raw.page_info?.duration);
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
    const h5Url: string = WeiboPostParser.officialWeiboHttpsUrl(info?.h5_url ?? '');
    if (h5Url.length > 0) {
      return h5Url;
    }
    const pageUrl: string = WeiboPostParser.officialWeiboHttpsUrl(pageInfo.page_url ?? '');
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
}
