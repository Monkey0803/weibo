import { WeiboJson } from './WeiboJson';
import { MediaUrlPolicy } from './MediaUrlPolicy';
import { SocialTextParser } from './SocialTextParser';
import { SocialTextContent, WeiboUser } from '../model/WeiboModels';

export interface ApiUser {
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

export class WeiboUserParser {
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

  static toUser(raw: ApiUser): WeiboUser {
    const user: WeiboUser = new WeiboUser();
    user.id = WeiboJson.id(raw.idstr ?? raw.id);
    user.name = raw.screen_name ?? '';
    user.avatarUrl = MediaUrlPolicy.first([raw.avatar_hd ?? '', raw.profile_image_url ?? '']);
    const description: SocialTextContent = SocialTextParser.parse(raw.description ?? '');
    user.description = description.text;
    user.descriptionEntities = description.entities;
    user.followersCount = WeiboUserParser.userCount(raw.followers_count);
    user.followingCount = WeiboUserParser.userCount(raw.follow_count ?? raw.friends_count);
    user.statusesCount = WeiboUserParser.userCount(raw.statuses_count);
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
}
