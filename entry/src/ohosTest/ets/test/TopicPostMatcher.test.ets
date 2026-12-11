import { describe, expect, it } from '@ohos/hypium';
import { EntitySearchRouteParam, WeiboPost } from '../../../main/ets/model/WeiboModels';
import { SocialTextParser } from '../../../main/ets/service/SocialTextParser';
import { TopicPostMatcher } from '../../../main/ets/service/TopicPostMatcher';

export default function topicPostMatcherTest() {
  describe('TopicPostMatcher', () => {
    it('matches_only_the_complete_topic_in_post_or_repost_text', 0, () => {
      const direct: WeiboPost = new WeiboPost();
      direct.text = '参加 #微博国际文化交流之夜#';
      const unrelated: WeiboPost = new WeiboPost();
      unrelated.text = '今日比分预测 #2026CFS世界总决赛#';
      const similar: WeiboPost = new WeiboPost();
      similar.text = '#微博国际文化交流之夜特别篇#';
      const repost: WeiboPost = new WeiboPost();
      repost.repost = direct;

      expect(TopicPostMatcher.matches(direct, '微博国际文化交流之夜')).assertTrue();
      expect(TopicPostMatcher.matches(repost, '微博国际文化交流之夜')).assertTrue();
      expect(TopicPostMatcher.matches(unrelated, '微博国际文化交流之夜')).assertFalse();
      expect(TopicPostMatcher.matches(similar, '微博国际文化交流之夜')).assertFalse();
    });

    it('matches_super_topic_markers_and_html_entities_by_exact_name', 0, () => {
      const raw: WeiboPost = new WeiboPost();
      raw.text = '#猫[超话]# 正文';
      const html: WeiboPost = new WeiboPost();
      const content = SocialTextParser.parse('', '<a href="/p/index?containerid=100808cat">猫</a> 正文');
      html.text = content.text;
      html.textEntities = content.entities;
      const repost: WeiboPost = new WeiboPost();
      repost.repost = html;
      expect(TopicPostMatcher.matches(raw, '猫')).assertTrue();
      expect(TopicPostMatcher.matches(html, '猫')).assertTrue();
      expect(TopicPostMatcher.matches(repost, '猫')).assertTrue();
      expect(TopicPostMatcher.matches(html, '小猫')).assertFalse();
      html.textEntities = [];
      expect(TopicPostMatcher.matches(html, '猫')).assertFalse();
    });

    it('builds_a_topic_route_with_a_tagged_query', 0, () => {
      const route: EntitySearchRouteParam = EntitySearchRouteParam.forTopic('#微博国际文化交流之夜#');
      expect(route.query).assertEqual('#微博国际文化交流之夜#');
      expect(route.title).assertEqual('#微博国际文化交流之夜#');
      expect(route.topicName).assertEqual('微博国际文化交流之夜');
    });
  });
}
