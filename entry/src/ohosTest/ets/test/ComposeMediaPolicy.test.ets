import { describe, expect, it } from '@ohos/hypium';
import { ComposeMediaPolicy } from '../../../main/ets/model/ComposeMediaModels';

export default function composeMediaPolicyTest() {
  describe('ComposeMediaPolicy', () => {
    it('allows_text_or_picture_content', 0, () => {
      expect(ComposeMediaPolicy.canSend('hello', 0, false)).assertTrue();
      expect(ComposeMediaPolicy.canSend('', 1, false)).assertTrue();
      expect(ComposeMediaPolicy.canSend('   ', 0, false)).assertFalse();
    });

    it('enforces_text_picture_and_sending_limits', 0, () => {
      expect(ComposeMediaPolicy.canSend('a'.repeat(2000), 9, false)).assertTrue();
      expect(ComposeMediaPolicy.canSend('a'.repeat(2001), 1, false)).assertFalse();
      expect(ComposeMediaPolicy.canSend('', 10, false)).assertFalse();
      expect(ComposeMediaPolicy.canSend('hello', 0, true)).assertFalse();
    });
  });
}
