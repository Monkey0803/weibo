import { WeiboPost } from '../model/WeiboModels';
import { PostDateFormatter } from './PostDateFormatter';

class PostTimelineEntry {
  readonly post: WeiboPost;
  readonly timestamp?: number;
  readonly originalIndex: number;

  constructor(post: WeiboPost, originalIndex: number) {
    this.post = post;
    this.timestamp = PostDateFormatter.timestamp(post.createdAt);
    this.originalIndex = originalIndex;
  }
}

export class PostTimelineSorter {
  static newestFirst(posts: WeiboPost[]): WeiboPost[] {
    const entries: PostTimelineEntry[] = [];
    posts.forEach((post: WeiboPost, index: number) => {
      entries.push(new PostTimelineEntry(post, index));
    });
    entries.sort((left: PostTimelineEntry, right: PostTimelineEntry): number => {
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
    const sorted: WeiboPost[] = [];
    entries.forEach((entry: PostTimelineEntry) => sorted.push(entry.post));
    return sorted;
  }

  static mergeNewestFirst(current: WeiboPost[], incoming: WeiboPost[]): WeiboPost[] {
    const merged: WeiboPost[] = current.slice();
    const ids: Set<string> = new Set<string>();
    current.forEach((post: WeiboPost) => ids.add(post.id));
    incoming.forEach((post: WeiboPost) => {
      if (!ids.has(post.id)) {
        ids.add(post.id);
        merged.push(post);
      }
    });
    return PostTimelineSorter.newestFirst(merged);
  }
}
