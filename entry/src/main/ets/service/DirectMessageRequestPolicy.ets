export class DirectMessageRequestPolicy {
  static readonly API_ORIGIN: string = 'https://api.weibo.com';
  static readonly REFERER: string = 'https://api.weibo.com/chat/';
  static readonly SOURCE: string = '209678993';
  static readonly PAGE_SIZE: number = 30;
  static readonly CONTACT_COUNT: number = 500;

  static contactsPath(cursor: string = '', timestamp: number = Date.now()): string {
    const query: string[] = [
      'special_source=3',
      'add_virtual_user=3%2C4',
      'is_include_group=0',
      'need_back=0%2C0',
      'is_include_folder=1',
      'count=' + DirectMessageRequestPolicy.CONTACT_COUNT.toString(),
      'source=' + DirectMessageRequestPolicy.SOURCE,
      't=' + timestamp.toString()
    ];
    if (cursor.length > 0 && cursor !== '0') {
      query.push('cursor=' + encodeURIComponent(cursor));
    }
    return '/webim/2/direct_messages/contacts.json?' + query.join('&');
  }

  static conversationPath(userId: string, maxId: string = '', timestamp: number = Date.now()): string {
    const cursor: string = maxId.length > 0 ? maxId : '0';
    return '/webim/2/direct_messages/conversation.json?convert_emoji=1&count=' +
      DirectMessageRequestPolicy.PAGE_SIZE.toString() + '&max_id=' + encodeURIComponent(cursor) +
      '&uid=' + encodeURIComponent(userId) + '&is_include_group=0&from_contacts=1&source=' +
      DirectMessageRequestPolicy.SOURCE + '&t=' + timestamp.toString();
  }

  static sendPath(): string {
    return '/webim/2/direct_messages/new.json';
  }

  static sendBody(userId: string, text: string): string {
    return 'text=' + encodeURIComponent(text) + '&uid=' + encodeURIComponent(userId) +
      '&source=' + DirectMessageRequestPolicy.SOURCE;
  }

  static previousId(value: string): string {
    if (value.length === 0 || !DirectMessageRequestPolicy.decimal(value)) {
      return '';
    }
    const digits: number[] = value.split('').map((character: string): number => Number.parseInt(character));
    let index: number = digits.length - 1;
    while (index >= 0 && digits[index] === 0) {
      digits[index] = 9;
      index--;
    }
    if (index < 0) {
      return '0';
    }
    digits[index] -= 1;
    const result: string = digits.join('').replace(/^0+/, '');
    return result.length > 0 ? result : '0';
  }

  private static decimal(value: string): boolean {
    for (let index: number = 0; index < value.length; index++) {
      const code: number = value.charCodeAt(index);
      if (code < 48 || code > 57) {
        return false;
      }
    }
    return true;
  }
}
