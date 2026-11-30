import { describe, expect, it } from '@ohos/hypium';
import { AccountCookieRecord } from '../../../main/ets/model/AccountModels';
import { AccountCookiePolicy } from '../../../main/ets/service/AccountCookiePolicy';

export default function accountCookiePolicyTest() {
  describe('AccountCookiePolicy', () => {
    it('restores_weibo_cookie_attributes', 0, () => {
      const cookie: AccountCookieRecord = new AccountCookieRecord('SUB', 'secret', '.weibo.cn', '/', '',
        true, true, true);
      expect(AccountCookiePolicy.restoreUrl(cookie)).assertEqual('https://weibo.cn/');
      expect(AccountCookiePolicy.restoreValue(cookie))
        .assertEqual('SUB=secret; Path=/; Domain=.weibo.cn; Secure; HttpOnly');
    });

    it('keeps_persistent_cookie_expiry', 0, () => {
      const cookie: AccountCookieRecord = new AccountCookieRecord('XSRF-TOKEN', 'token', 'm.weibo.cn', '/api',
        'Wed, 01 Jan 2031 00:00:00 GMT', false, false, true);
      expect(AccountCookiePolicy.restoreValue(cookie)).assertEqual(
        'XSRF-TOKEN=token; Path=/api; Domain=m.weibo.cn; Expires=Wed, 01 Jan 2031 00:00:00 GMT; Secure');
    });
  });
}
