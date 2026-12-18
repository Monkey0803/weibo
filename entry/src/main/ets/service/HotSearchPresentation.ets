import { WeiboHotTopic } from '../model/WeiboModels';

export enum HotSearchRankKind {
  NORMAL,
  PINNED,
  COMMERCIAL,
  FIRST,
  SECOND,
  THIRD
}

/** 仅解释榜单展示语义，不改变接口顺序或原始排名。 */
export class HotSearchPresentation {
  static rankKind(topic: WeiboHotTopic): HotSearchRankKind {
    if (topic.label === '商') {
      return HotSearchRankKind.COMMERCIAL;
    }
    if (topic.rank === 0) {
      return HotSearchRankKind.PINNED;
    }
    if (topic.rank === 1) {
      return HotSearchRankKind.FIRST;
    }
    if (topic.rank === 2) {
      return HotSearchRankKind.SECOND;
    }
    if (topic.rank === 3) {
      return HotSearchRankKind.THIRD;
    }
    return HotSearchRankKind.NORMAL;
  }
}
