import { WeiboPost } from '../model/WeiboModels';

export class SearchPostMatcher {
  static matches(post: WeiboPost, keyword: string): boolean {
    const normalizedKeyword: string = SearchPostMatcher.normalize(keyword);
    if (normalizedKeyword.length === 0) {
      return true;
    }
    return SearchPostMatcher.matchesPost(post, normalizedKeyword);
  }

  static filter(posts: WeiboPost[], keyword: string): WeiboPost[] {
    return posts.filter((post: WeiboPost): boolean => SearchPostMatcher.matches(post, keyword));
  }

  private static matchesPost(post: WeiboPost, normalizedKeyword: string): boolean {
    if (SearchPostMatcher.normalize(post.text).includes(normalizedKeyword) ||
      SearchPostMatcher.normalize(post.media.pageTitle).includes(normalizedKeyword)) {
      return true;
    }
    return post.repost !== undefined && SearchPostMatcher.matchesPost(post.repost, normalizedKeyword);
  }

  private static normalize(value: string): string {
    return value.trim().toLowerCase().replace(/\s+/g, ' ');
  }
}
