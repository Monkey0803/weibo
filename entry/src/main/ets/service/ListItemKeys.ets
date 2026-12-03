import { DirectMessage } from '../model/DirectMessageModels';
import { WeiboComment, WeiboPost, WeiboUser } from '../model/WeiboModels';
import { WeiboNotification } from '../model/NotificationModels';

/** 为 Repeat.virtualScroll 生成稳定业务 key。 */
export class ListItemKeys {
  static messages(items: DirectMessage[]): string[] {
    return items.map((item: DirectMessage): string => item.id);
  }

  static messageAtKey(items: DirectMessage[], index: number, key: string): DirectMessage | undefined {
    return items[index]?.id === key ? items[index] : items.find((item: DirectMessage): boolean => item.id === key);
  }

  static posts(posts: WeiboPost[]): string[] {
    return posts.map((post: WeiboPost): string => post.id);
  }

  static postAtKey(posts: WeiboPost[], index: number, key: string): WeiboPost | undefined {
    const indexed: WeiboPost | undefined = posts[index];
    if (indexed?.id === key) {
      return indexed;
    }
    return posts.find((post: WeiboPost): boolean => post.id === key);
  }

  static users(users: WeiboUser[]): string[] {
    return users.map((user: WeiboUser): string => user.id);
  }

  static userAtKey(users: WeiboUser[], index: number, key: string): WeiboUser | undefined {
    return users[index]?.id === key ? users[index] : users.find((user: WeiboUser): boolean => user.id === key);
  }

  static comments(comments: WeiboComment[]): string[] {
    return comments.map((comment: WeiboComment): string => comment.id);
  }

  static notifications(items: WeiboNotification[]): string[] {
    return items.map((item: WeiboNotification): string => item.id);
  }
}
