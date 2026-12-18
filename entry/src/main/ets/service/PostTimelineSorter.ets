import { ListMerge } from './ListMerge';
import { WeiboComment, WeiboPost } from '../model/WeiboModels';
import { PostDateFormatter } from './PostDateFormatter';

class PostTimelineEntry<T> {
  readonly post: T;
  readonly timestamp?: number;
  readonly originalIndex: number;

  constructor(post: T, originalIndex: number, date: string) {
    this.post = post;
    this.timestamp = PostDateFormatter.timestamp(date);
    this.originalIndex = originalIndex;
  }
}

export class PostTimelineSorter {
  static newestFirst(posts: WeiboPost[]): WeiboPost[] {
    return PostTimelineSorter.sorted<WeiboPost>(posts, (post: WeiboPost): string => post.createdAt);
  }

  static newestComments(items: WeiboComment[]): WeiboComment[] {
    return PostTimelineSorter.sorted<WeiboComment>(items, (comment: WeiboComment): string => comment.createdAt);
  }

  private static sorted<T>(items: T[], date: (item: T) => string): T[] {
    const entries = items.map((item: T, index: number): PostTimelineEntry<T> =>
      new PostTimelineEntry<T>(item, index, date(item)));
    entries.sort((left: PostTimelineEntry<T>, right: PostTimelineEntry<T>): number => {
      if (left.timestamp === undefined && right.timestamp === undefined) {
        return left.originalIndex - right.originalIndex;
      }
      if (left.timestamp === undefined) {
        return 1;
      }
      if (right.timestamp === undefined) {
        return -1;
      }
      const timeDifference: number = right.timestamp - left.timestamp;
      return timeDifference !== 0 ? timeDifference : left.originalIndex - right.originalIndex;
    });
    const sorted: T[] = [];
    entries.forEach((entry: PostTimelineEntry<T>) => sorted.push(entry.post));
    return sorted;
  }

  static mergeNewestFirst(current: WeiboPost[], incoming: WeiboPost[]): WeiboPost[] {
    const merged: WeiboPost[] = ListMerge.appendUnique<WeiboPost>(current, incoming,
      (post: WeiboPost): string => post.id);
    return merged.length > current.length ? PostTimelineSorter.newestFirst(merged) : current;
  }
}
