import { describe, it, expect } from '@ohos/hypium';
import {
  DirectMessage,
  DirectMessageConversationPage,
  DirectMessagePage
} from '../../../main/ets/model/DirectMessageModels';
import { WeiboDirectMessageParser } from '../../../main/ets/service/WeiboDirectMessageParser';

export default function weiboDirectMessageParserTest() {
  describe('WeiboDirectMessageParser', () => {
    it('parses_conversations_and_unread_counts', 0, () => {
      const page: DirectMessageConversationPage = WeiboDirectMessageParser.parseConversations(
        '{"contacts":[{"user":{"idstr":"u1","screen_name":"Alice","avatar_hd":"avatar"},' +
        '"message":{"mid":"9","text":"Hello &amp; hi","created_at":"now"},' +
        '"unread_count":3}],"next_cursor":"8"}');
      expect(page.items.length).assertEqual(1);
      expect(page.items[0].user.name).assertEqual('Alice');
      expect(page.items[0].lastMessage.text).assertEqual('Hello & hi');
      expect(page.items[0].unreadCount).assertEqual(3);
      expect(page.nextCursor).assertEqual('8');
      expect(page.hasMore).assertTrue();
    });

    it('parses_messages_in_chronological_order_and_marks_outgoing', 0, () => {
      const page: DirectMessagePage = WeiboDirectMessageParser.parseMessages(
        '{"direct_messages":[' +
        '{"mid":"12","text":"new","sender_idstr":"me","recipient_idstr":"u1"},' +
        '{"mid":"11","text":"old","sender_idstr":"u1","recipient_idstr":"me"}]}', 'me', 2);
      expect(page.items.length).assertEqual(2);
      expect(page.items[0].text).assertEqual('old');
      expect(page.items[0].outgoing).assertFalse();
      expect(page.items[1].outgoing).assertTrue();
      expect(page.nextCursor).assertEqual('10');
    });

    it('parses_nested_sent_message', 0, () => {
      const item: DirectMessage = WeiboDirectMessageParser.parseSent(
        '{"direct_message":{"idstr":"20","text":"sent","sender_idstr":"me","recipient_idstr":"u1"}}',
        'me');
      expect(item.id).assertEqual('20');
      expect(item.text).assertEqual('sent');
      expect(item.outgoing).assertTrue();
    });

    it('rejects_unknown_shapes_for_response_diagnostics', 0, () => {
      let contactsRejected: boolean = false;
      try {
        WeiboDirectMessageParser.parseConversations('{"data":{"unexpected":[]}}');
      } catch (_error) {
        contactsRejected = true;
      }
      expect(contactsRejected).assertTrue();
      let messagesRejected: boolean = false;
      try {
        WeiboDirectMessageParser.parseMessages('{"data":{"unexpected":[]}}', 'me');
      } catch (_error) {
        messagesRejected = true;
      }
      expect(messagesRejected).assertTrue();
    });
  });
}
