import { WeiboMediaKind, WeiboPost } from '../model/WeiboModels';

export enum PostCategory {
  ALL = 0,
  IMAGES = 1,
  VIDEOS = 2
}

export class PostFilter {
  static matches(post: WeiboPost, category: PostCategory, keyword: string = ''): boolean {
    const term = keyword.trim().toLowerCase();
    const matchesText = !term || PostFilter.contains(post, term);
    return matchesText && PostFilter.hasMedia(post, category);
  }

  private static contains(post: WeiboPost, term: string): boolean {
    return post.text.toLowerCase().includes(term) || post.user.name.toLowerCase().includes(term) ||
      (post.repost !== undefined && PostFilter.contains(post.repost, term));
  }

  private static hasMedia(post: WeiboPost, category: PostCategory): boolean {
    if (category === PostCategory.ALL) { return true; }
    if (category === PostCategory.IMAGES && post.media.imageUrls.length > 0) { return true; }
    if (category === PostCategory.VIDEOS && post.media.kind === WeiboMediaKind.VIDEO) { return true; }
    return post.repost !== undefined && PostFilter.hasMedia(post.repost, category);
  }
}
