import { describe, it, expect } from '@ohos/hypium';
import { WeiboComment, WeiboPost } from '../../../main/ets/model/WeiboModels';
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
    it('keeps_home_reading_position_across_header_footer_and_empty_filters', 0, (): void => {
      const keys: string[] = ['first', 'second', 'last'];
      expect(ListItemKeys.feedAnchor(keys, 0, '')).assertEqual('first');
      expect(ListItemKeys.feedAnchor(keys, 2, '')).assertEqual('second');
      expect(ListItemKeys.feedAnchor(keys, 4, '')).assertEqual('last');
      expect(ListItemKeys.feedAnchor([], 0, 'second')).assertEqual('second');
      expect(ListItemKeys.feedAnchor(keys, -1, 'last')).assertEqual('last');
    });

    it('sorts_loaded_comments_without_mutating_server_order', 0, (): void => {
      const old = new WeiboComment();
      old.createdAt = 'Fri Nov 27 08:00:00 +0800 2026';
      const recent = new WeiboComment();
      recent.createdAt = 'Sun Nov 29 09:00:00 +0800 2026';
      const server = [old, new WeiboComment(), recent];
      const ordered = PostTimelineSorter.newestComments(server);
      expect(ordered[0] === recent).assertTrue();
      expect(server[0] === old).assertTrue();
      expect(ordered[2] === server[1]).assertTrue();
    });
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

    it('keeps_the_same_list_when_the_next_page_only_repeats_posts', 0, () => {
      const current: WeiboPost[] = [timelinePost('one', 'Sun Nov 29 09:00:00 +0800 2026')];
      const duplicate: WeiboPost[] = [timelinePost('one', 'Sun Nov 29 09:00:00 +0800 2026')];

      expect(PostTimelineSorter.mergeNewestFirst(current, duplicate) === current).assertTrue();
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
