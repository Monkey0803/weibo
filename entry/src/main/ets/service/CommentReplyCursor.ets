/** 回复接口的游标含 max_id 与 max_id_type；保持 Repository 的字符串游标接口。 */
export class CommentReplyCursor {
  readonly id: string;
  readonly type: string;

  constructor(cursor: string) {
    const parts: string[] = cursor.split(':');
    this.type = parts.length === 3 && parts[0] === 'reply' ? parts[1] : '0';
    this.id = parts.length === 3 && parts[0] === 'reply' ? parts[2] : cursor;
  }

  static encode(id: string, type: string): string {
    if (id.length === 0 || id === '0') { return ''; }
    if (!/^\d+$/.test(type)) { throw new Error('invalid reply cursor type'); }
    return type === '0' ? id : 'reply:' + type + ':' + id;
  }
}
