import { WeiboPost } from '../model/WeiboModels';

export class TopicPostMatcher {
  static matches(post: WeiboPost, topicName: string): boolean {
    const name: string = topicName.trim();
    if (name.length === 0) {
      return true;
    }
    const tag: string = '#' + name + '#';
    return post.text.includes(tag) || (post.repost !== undefined && post.repost.text.includes(tag));
  }

  static filter(posts: WeiboPost[], topicName: string): WeiboPost[] {
    return posts.filter((post: WeiboPost): boolean => TopicPostMatcher.matches(post, topicName));
  }
}
