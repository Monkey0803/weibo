/** 评论流接口的游标含 max_id 与 max_id_type；保持 Repository 的字符串游标接口。 */
export class CommentFlowCursor {
  readonly id: string;
  readonly type: string;

  constructor(cursor: string, prefix: string = 'flow') {
    const parts: string[] = cursor.split(':');
    this.type = parts.length === 3 && parts[0] === prefix ? parts[1] : '0';
    this.id = parts.length === 3 && parts[0] === prefix ? parts[2] : cursor;
  }

  static encode(id: string, type: string, prefix: string = 'flow'): string {
    if (id.length === 0 || id === '0') { return ''; }
    if (!/^\d+$/.test(type)) { throw new Error('invalid comment flow cursor type'); }
    return type === '0' ? id : prefix + ':' + type + ':' + id;
  }
}
