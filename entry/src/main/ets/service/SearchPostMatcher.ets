import { WeiboPost } from '../model/WeiboModels';
export class SearchPostMatcher {
  static matches(post: WeiboPost, keyword: string): boolean {
    const tokens: string[] = SearchPostMatcher.normalize(keyword).split(' ').filter((word: string): boolean => word.length > 0);
    return tokens.every((token: string): boolean => SearchPostMatcher.matchesPost(post, token));
  }
  static filter(posts: WeiboPost[], keyword: string): WeiboPost[] {
    return posts.filter((post: WeiboPost): boolean => SearchPostMatcher.matches(post, keyword));
  }
  private static matchesPost(post: WeiboPost, token: string): boolean {
    return SearchPostMatcher.normalize(post.text).includes(token) ||
      SearchPostMatcher.normalize(post.media.pageTitle).includes(token) ||
      SearchPostMatcher.normalize(post.user.name).includes(token) ||
      (post.repost !== undefined && SearchPostMatcher.matchesPost(post.repost, token));
  }
  private static normalize(text: string): string { return text.trim().toLowerCase().replace(/\s+/g, ' '); }
}
