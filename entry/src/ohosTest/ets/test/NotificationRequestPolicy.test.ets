import { describe, it, expect } from '@ohos/hypium';
import { NotificationKind } from '../../../main/ets/model/NotificationModels';
import { NotificationRequestPolicy } from '../../../main/ets/service/NotificationRequestPolicy';

export default function notificationRequestPolicyTest() {
  describe('NotificationRequestPolicy', () => {
    it('builds_read_only_notification_paths', 0, () => {
      expect(NotificationRequestPolicy.listPath(NotificationKind.COMMENT, 1))
        .assertEqual('/ajax/message/cmt?page=1');
      expect(NotificationRequestPolicy.listPath(NotificationKind.LIKE, 2))
        .assertEqual('/ajax/message/attitudes?count=20');
      expect(NotificationRequestPolicy.listPath(NotificationKind.MENTION, 3))
        .assertEqual('/ajax/statuses/mentions?page=3');
      expect(NotificationRequestPolicy.commentMentionPath(3))
        .assertEqual('/ajax/comments/mentions?page=3');
      expect(NotificationRequestPolicy.likeFallbackPaths('12+3')[0])
        .assertEqual('/ajax/message/attitudes?count=20&max_id=12%2B3');
      expect(NotificationRequestPolicy.unreadPath()).assertEqual('/api/remind/unread');
      expect(NotificationRequestPolicy.REFERER).assertEqual('https://m.weibo.cn/message/msglist');
      expect(NotificationRequestPolicy.DESKTOP_REFERER).assertEqual('https://weibo.com/at/weibo');
    });

    it('normalizes_invalid_page_numbers', 0, () => {
      expect(NotificationRequestPolicy.listPath(NotificationKind.COMMENT, 0))
        .assertEqual('/ajax/message/cmt?page=1');
    });
  });
}
