import { describe, it, expect } from '@ohos/hypium';
import { WeiboParser } from '../../../main/ets/service/WeiboParser';
import { HotSearchPresentation, HotSearchRankKind } from '../../../main/ets/service/HotSearchPresentation';
import { WeiboHotTopic } from '../../../main/ets/model/WeiboModels';

export default function hotSearchPresentationTest() {
  describe('HotSearchPresentation', () => {
    it('distinguishes_pinned_commercial_and_duplicate_api_ranks', 0, () => {
      const topics: WeiboHotTopic[] = WeiboParser.parseHotTopics(
        '{"data":{"realtime":[{"word":"置顶话题","rank":0},' +
        '{"word":"榜首","rank":1},{"word":"正常第二名","rank":2},' +
        '{"word":"商业话题","rank":2,"icon_desc":"商"},{"word":"第三名","rank":3}]}}');
      expect(HotSearchPresentation.rankKind(topics[0])).assertEqual(HotSearchRankKind.PINNED);
      expect(HotSearchPresentation.rankKind(topics[1])).assertEqual(HotSearchRankKind.FIRST);
      expect(HotSearchPresentation.rankKind(topics[2])).assertEqual(HotSearchRankKind.SECOND);
      expect(HotSearchPresentation.rankKind(topics[3])).assertEqual(HotSearchRankKind.COMMERCIAL);
      expect(HotSearchPresentation.rankKind(topics[4])).assertEqual(HotSearchRankKind.THIRD);
      expect(topics[3].rank).assertEqual(2);
      expect(topics[3].word).assertEqual('商业话题');
    });

    it('commercial_label_takes_precedence_over_pinned_and_podium', 0, () => {
      const topic: WeiboHotTopic = new WeiboHotTopic();
      topic.label = '商';
      topic.rank = 0;
      expect(HotSearchPresentation.rankKind(topic)).assertEqual(HotSearchRankKind.COMMERCIAL);
      topic.rank = 1;
      expect(HotSearchPresentation.rankKind(topic)).assertEqual(HotSearchRankKind.COMMERCIAL);
    });

    it('preserves_unknown_labels_and_unranked_values', 0, () => {
      const topic: WeiboHotTopic = new WeiboHotTopic();
      topic.rank = 4;
      topic.label = '荐';
      expect(HotSearchPresentation.rankKind(topic)).assertEqual(HotSearchRankKind.NORMAL);
      expect(topic.label).assertEqual('荐');
      topic.rank = -1;
      expect(HotSearchPresentation.rankKind(topic)).assertEqual(HotSearchRankKind.NORMAL);
    });
  });
}
