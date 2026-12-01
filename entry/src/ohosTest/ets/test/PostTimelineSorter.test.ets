import { describe, it, expect } from '@ohos/hypium';
import { WeiboPost } from '../../../main/ets/model/WeiboModels';
import { PostTimelineSorter } from '../../../main/ets/service/PostTimelineSorter';
import { ListItemKeys } from '../../../main/ets/service/ListItemKeys';

function timelinePost(id: string, createdAt: string): WeiboPost {
  const post: WeiboPost = new WeiboPost();
  post.id = id;
  post.createdAt = createdAt;
  return post;
}

export default function postTimelineSorterTest() {
  describe('PostTimelineSorter', () => {
    it('sorts_newest_first_and_keeps_ties_stable', 0, () => {
      const posts: WeiboPost[] = [
        timelinePost('old', 'Fri Nov 27 08:00:00 +0800 2026'),
        timelinePost('same-first', 'Sat Nov 28 10:00:00 +0800 2026'),
        timelinePost('invalid-first', ''),
        timelinePost('new', 'Sun Nov 29 09:00:00 +0800 2026'),
        timelinePost('same-second', 'Sat Nov 28 10:00:00 +0800 2026'),
        timelinePost('invalid-second', 'unknown date')
      ];

      const sorted: WeiboPost[] = PostTimelineSorter.newestFirst(posts);

      expect(sorted.map((post: WeiboPost) => post.id).join(','))
        .assertEqual('new,same-first,same-second,old,invalid-first,invalid-second');
      expect(posts[0].id).assertEqual('old');
    });

    it('deduplicates_pages_before_sorting_the_combined_timeline', 0, () => {
      const current: WeiboPost[] = [
        timelinePost('old', 'Fri Nov 27 08:00:00 +0800 2026'),
        timelinePost('invalid', '')
      ];
      const incoming: WeiboPost[] = [
        timelinePost('new', 'Sun Nov 29 09:00:00 +0800 2026'),
        timelinePost('old', 'Sun Nov 29 10:00:00 +0800 2026')
      ];

      const merged: WeiboPost[] = PostTimelineSorter.mergeNewestFirst(current, incoming);

      expect(merged.map((post: WeiboPost) => post.id).join(',')).assertEqual('new,old,invalid');
      expect(merged.length).assertEqual(3);
    });

    it('resolves_a_reused_item_by_its_key_after_reordering', 0, () => {
      const old: WeiboPost = timelinePost('old', 'Fri Nov 27 08:00:00 +0800 2026');
      const newer: WeiboPost = timelinePost('newer', 'Sun Nov 29 09:00:00 +0800 2026');
      const reordered: WeiboPost[] = PostTimelineSorter.newestFirst([old, newer]);

      expect(ListItemKeys.postAtKey(reordered, 0, 'old')?.id).assertEqual('old');
      expect(ListItemKeys.postAtKey(reordered, 1, 'newer')?.id).assertEqual('newer');
      expect(ListItemKeys.postAtKey(reordered, 0, 'missing')).assertUndefined();
    });
  });
}
