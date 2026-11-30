import { describe, it, expect } from '@ohos/hypium';
import { DirectMessageRequestPolicy } from '../../../main/ets/service/DirectMessageRequestPolicy';

export default function directMessageRequestPolicyTest() {
  describe('DirectMessageRequestPolicy', () => {
    it('builds_contacts_and_conversation_paths', 0, () => {
      expect(DirectMessageRequestPolicy.contactsPath('', 123))
        .assertContain('/webim/2/direct_messages/contacts.json?');
      expect(DirectMessageRequestPolicy.contactsPath('next cursor', 123))
        .assertContain('cursor=next%20cursor');
      expect(DirectMessageRequestPolicy.conversationPath('u 1', '998', 123))
        .assertContain('max_id=998&uid=u%201');
    });

    it('encodes_send_body_without_losing_unicode', 0, () => {
      const body: string = DirectMessageRequestPolicy.sendBody('u&1', '你好 & hi');
      expect(body).assertContain('text=%E4%BD%A0%E5%A5%BD%20%26%20hi');
      expect(body).assertContain('uid=u%261');
      expect(body).assertContain('source=209678993');
    });

    it('decrements_large_decimal_ids_without_number_precision_loss', 0, () => {
      expect(DirectMessageRequestPolicy.previousId('12345678901234567890'))
        .assertEqual('12345678901234567889');
      expect(DirectMessageRequestPolicy.previousId('1000')).assertEqual('999');
      expect(DirectMessageRequestPolicy.previousId('0')).assertEqual('0');
      expect(DirectMessageRequestPolicy.previousId('not-id')).assertEqual('');
    });
  });
}
