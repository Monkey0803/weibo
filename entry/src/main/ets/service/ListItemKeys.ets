import { WeiboComment, WeiboPost, WeiboUser } from '../model/WeiboModels';

/** 为 Repeat.virtualScroll 生成稳定业务 key。 */
export class ListItemKeys {
  static posts(posts: WeiboPost[]): string[] {
    return posts.map((post: WeiboPost): string => post.id);
  }

  static users(users: WeiboUser[]): string[] {
    return users.map((user: WeiboUser): string => user.id);
  }

  static comments(comments: WeiboComment[]): string[] {
    return comments.map((comment: WeiboComment): string => comment.id);
  }
}
