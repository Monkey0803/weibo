import { describe, it, expect } from '@ohos/hypium';
import {
  NotificationKind,
  NotificationPageResult,
  NotificationUnreadCounts
} from '../../../main/ets/model/NotificationModels';
import { WeiboNotificationParser } from '../../../main/ets/service/WeiboNotificationParser';

export default function weiboNotificationParserTest() {
  describe('WeiboNotificationParser', () => {
    it('rejects_notifications_without_any_identity', 0, () => {
      let rejected: boolean = false;
      try { WeiboNotificationParser.parsePage('{"data":{"list":[{}]}}', NotificationKind.COMMENT, 1); }
      catch (_error) { rejected = true; }
      expect(rejected).assertTrue();
    });

    it('rejects_invalid_unread_counts_instead_of_showing_zero', 0, () => {
      const invalid: string[] = ['{"data":{"cmt":"invalid"}}', '{"data":{"cmt":-1}}',
        '{"unread_message":{"cmt":null}}', '{"data":{"cmt":0,"attitudes":"8"}}', '{"cmt":0,"attitudes":[]}'];
      invalid.forEach((source: string): void => {
        let rejected: boolean = false;
        try { WeiboNotificationParser.parseUnread(source); } catch (_error) { rejected = true; }
        expect(rejected).assertTrue();
      });
    });

    it('parses_comment_notification_and_target_post', 0, () => {
      const page: NotificationPageResult = WeiboNotificationParser.parsePage('{"ok":1,"data":{"data":[' +
        '{"idstr":"n1","text":"Nice<br>post","created_at":"now",' +
        '"user":{"idstr":"u1","screen_name":"Alice","profile_image_url":"avatar"},' +
        '"status":{"idstr":"p1","text":"Target &amp; post"}}],"max_id":2}}',
      NotificationKind.COMMENT, 1);
      expect(page.items.length).assertEqual(1);
      expect(page.items[0].actor.name).assertEqual('Alice');
      expect(page.items[0].text).assertEqual('Nice\npost');
      expect(page.items[0].targetPostId).assertEqual('p1');
      expect(page.items[0].targetPostText).assertEqual('Target & post');
      expect(page.hasMore).assertTrue();
      expect(page.nextPage).assertEqual(2);
    });

    it('parses_nested_comment_actor_and_deduplicates', 0, () => {
      const page: NotificationPageResult = WeiboNotificationParser.parsePage('{"data":{"list":[' +
        '{"id":"n2","comment":{"text_raw":"@me hello","user":{"id":"u2","screen_name":"Bob"}},' +
        '"mblog":{"mid":"p2","text_raw":"Post"}},' +
        '{"id":"n2","text":"duplicate"}]}}', NotificationKind.MENTION, 1);
      expect(page.items.length).assertEqual(1);
      expect(page.items[0].actor.id).assertEqual('u2');
      expect(page.items[0].kind).assertEqual(NotificationKind.MENTION);
      expect(page.items[0].targetPostId).assertEqual('p2');
    });

    it('parses_desktop_mention_status_as_the_target_post', 0, () => {
      const page: NotificationPageResult = WeiboNotificationParser.parsePage(
        '{"ok":1,"data":{"statuses":[{"idstr":"p3","text_raw":"Hello @me",' +
        '"user":{"idstr":"u3","screen_name":"Carol"}}]}}', NotificationKind.MENTION, 1);
      expect(page.items.length).assertEqual(1);
      expect(page.items[0].actor.name).assertEqual('Carol');
      expect(page.items[0].targetPostId).assertEqual('p3');
      expect(page.items[0].targetPostText).assertEqual('Hello @me');
    });

    it('parses_desktop_like_attitudes_and_cursor', 0, () => {
      const page: NotificationPageResult = WeiboNotificationParser.parsePage(
        '{"ok":1,"data":{"attitudes":[{"id":"l1","created_at":"now",' +
        '"user":{"id":"u4","screen_name":"Dave","avatar_hd":"avatar"},' +
        '"page_info":{"mblogid":"p4","content2":"Liked post"}}],"next_cursor":"998"}}',
      NotificationKind.LIKE, 1);
      expect(page.items.length).assertEqual(1);
      expect(page.items[0].actor.name).assertEqual('Dave');
      expect(page.items[0].targetPostId).assertEqual('p4');
      expect(page.items[0].targetPostText).assertEqual('Liked post');
      expect(page.nextCursor).assertEqual('998');
      expect(page.hasMore).assertTrue();
    });

    it('stops_like_pagination_without_a_cursor', 0, () => {
      const page: NotificationPageResult = WeiboNotificationParser.parsePage(
        '{"ok":1,"data":{"attitudes":[' +
        '{"id":"1"},{"id":"2"},{"id":"3"},{"id":"4"},{"id":"5"},' +
        '{"id":"6"},{"id":"7"},{"id":"8"},{"id":"9"},{"id":"10"}],"next_cursor":0}}',
      NotificationKind.LIKE, 2);
      expect(page.items.length).assertEqual(10);
      expect(page.nextCursor).assertEqual('');
      expect(page.hasMore).assertFalse();
      expect(page.nextPage).assertEqual(2);
    });

    it('parses_unread_aliases_and_sums_mention_parts', 0, () => {
      const counts: NotificationUnreadCounts = WeiboNotificationParser.parseUnread(
        '{"data":{"unread_message":{"cmt":2,"attitude":3,"mention_status":4,"mention_cmt":5}}}');
      expect(counts.comments).assertEqual(2);
      expect(counts.likes).assertEqual(3);
      expect(counts.mentions).assertEqual(9);
      expect(counts.total()).assertEqual(14);

      const aliases: NotificationUnreadCounts = WeiboNotificationParser.parseUnread(
        '{"cmt":1,"likes":2,"mentions":3}');
      expect(aliases.total()).assertEqual(6);
    });

    it('rejects_unknown_list_shapes_for_drift_diagnostics', 0, () => {
      let rejected: boolean = false;
      try {
        WeiboNotificationParser.parsePage('{"ok":1,"data":{"unexpected":[]}}',
          NotificationKind.COMMENT, 1);
      } catch (_error) {
        rejected = true;
      }
      expect(rejected).assertTrue();
    });

    it('accepts_explicit_zero_counts_and_rejects_unknown_unread_shapes', 0, () => {
      const zero: NotificationUnreadCounts = WeiboNotificationParser.parseUnread(
        '{"data":{"unread_message":{"cmt":0,"attitude":0,"mention_status":0,"mention_cmt":0}}}');
      expect(zero.total()).assertEqual(0);
      let rejected: boolean = false;
      try {
        WeiboNotificationParser.parseUnread('{"ok":1,"data":{"unexpected":0}}');
      } catch (_error) {
        rejected = true;
      }
      expect(rejected).assertTrue();

      let rootAttitudesRejected: boolean = false;
      try {
        WeiboNotificationParser.parseUnread('{"attitudes":[]}');
      } catch (_error) {
        rootAttitudesRejected = true;
      }
      expect(rootAttitudesRejected).assertTrue();
    });
  });
}
