import { SocialTextEntity, SocialTextEntityKind, WeiboPost } from '../model/WeiboModels';

export class TopicPostMatcher {
  static matches(post: WeiboPost, topicName: string): boolean {
    const name: string = topicName.trim();
    if (name.length === 0) {
      return true;
    }
    return TopicPostMatcher.matchesOwnText(post, name) ||
      (post.repost !== undefined && TopicPostMatcher.matchesOwnText(post.repost, name));
  }

  private static matchesOwnText(post: WeiboPost, name: string): boolean {
    return post.text.includes('#' + name + '#') || post.text.includes('#' + name + '[超话]#') ||
      post.textEntities.some((entity: SocialTextEntity): boolean =>
        entity.kind === SocialTextEntityKind.TOPIC && entity.query === name);
  }

  static filter(posts: WeiboPost[], topicName: string): WeiboPost[] {
    return posts.filter((post: WeiboPost): boolean => TopicPostMatcher.matches(post, topicName));
  }
}
