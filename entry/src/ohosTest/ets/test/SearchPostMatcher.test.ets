import { describe, expect, it } from '@ohos/hypium';
import { WeiboPost } from '../../../main/ets/model/WeiboModels';
import { SearchPostMatcher } from '../../../main/ets/service/SearchPostMatcher';

export default function searchPostMatcherTest() {
  describe('SearchPostMatcher', () => {
    it('matches_post_repost_and_media_content_case_insensitively', 0, () => {
      const direct: WeiboPost = new WeiboPost();
      direct.text = 'Tonight NBA Finals';
      const repost: WeiboPost = new WeiboPost();
      repost.repost = direct;
      const media: WeiboPost = new WeiboPost();
      media.media.pageTitle = 'NBA highlights';

      expect(SearchPostMatcher.matches(direct, 'nba')).assertTrue();
      expect(SearchPostMatcher.matches(repost, 'NBA')).assertTrue();
      expect(SearchPostMatcher.matches(media, ' nba ')).assertTrue();
      expect(SearchPostMatcher.matches(direct, 'NBA   Finals')).assertTrue();
    });

    it('matches_author_names_but_excludes_unrelated_posts', 0, () => {
      const authorOnly: WeiboPost = new WeiboPost();
      authorOnly.user.name = 'NBA daily';
      authorOnly.user.description = 'Basketball news';
      authorOnly.text = 'AMG C 63 S E PERFORMANCE';
      const unrelated: WeiboPost = new WeiboPost();
      unrelated.text = '今天的汽车试驾体验';

      expect(SearchPostMatcher.matches(authorOnly, 'NBA')).assertTrue();
      expect(SearchPostMatcher.matches(unrelated, 'NBA')).assertFalse();
      expect(SearchPostMatcher.filter([authorOnly, unrelated], 'NBA').length).assertEqual(1);
    });

    it('keeps_posts_when_the_keyword_is_empty', 0, () => {
      const post: WeiboPost = new WeiboPost();
      post.text = '任意内容';
      expect(SearchPostMatcher.matches(post, '  ')).assertTrue();
    });
  });
}
