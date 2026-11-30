import { AccountCookieRecord } from '../model/AccountModels';

export class AccountCookiePolicy {
  static restoreUrl(cookie: AccountCookieRecord): string {
    const host: string = cookie.domain.startsWith('.') ? cookie.domain.substring(1) : cookie.domain;
    return 'https://' + host + (cookie.path.length > 0 ? cookie.path : '/');
  }

  static restoreValue(cookie: AccountCookieRecord): string {
    let value: string = cookie.name + '=' + cookie.value + '; Path=' +
      (cookie.path.length > 0 ? cookie.path : '/');
    if (cookie.domain.length > 0) {
      value += '; Domain=' + cookie.domain;
    }
    if (!cookie.session && cookie.expiresDate.length > 0) {
      value += '; Expires=' + cookie.expiresDate;
    }
    if (cookie.secure) {
      value += '; Secure';
    }
    if (cookie.httpOnly) {
      value += '; HttpOnly';
    }
    return value;
  }
}
