/** 在 JSON 数字转成 IEEE754 前保留业务 ID；跳过字符串内容，不改计数及普通文案。 */
export class WeiboJson {
  private static readonly ID_FIELDS: string[] = ['id', 'mid', 'uid', 'user_id', 'sender_id', 'recipient_id',
    'max_id', 'since_id', 'next_cursor', 'cursor', 'rootid', 'reply_id', 'comment_id', 'status_id'];

  static parse<T>(content: string): T {
    return JSON.parse(WeiboJson.preserveIds(content)) as T;
  }

  /** 上传接口可能返回 JSONP 文本；仅提取对象内容，不执行回调。 */
  static objectContent(content: string): string {
    const start: number = content.indexOf('{');
    const end: number = content.lastIndexOf('}');
    return start >= 0 && end >= start ? content.substring(start, end + 1) : content;
  }

  private static stringEnd(source: string, start: number): number {
    let index: number = start + 1;
    while (index < source.length) {
      if (source[index] === '\\') { index += 2; continue; }
      if (source[index] === '"') { return index + 1; }
      index++;
    }
    throw new Error('unterminated JSON string');
  }

  private static preserveIds(source: string): string {
    const output: string[] = [];
    let index: number = 0;
    let depth: number = 0;
    while (index < source.length) {
      const character: string = source[index];
      if (character === '{' || character === '[') {
        depth++;
        if (depth > 64) { throw new Error('JSON nesting exceeds limit'); }
      } else if (character === '}' || character === ']') { depth--; }
      if (character !== '"') { output.push(character); index++; continue; }
      const end: number = WeiboJson.stringEnd(source, index);
      const literal: string = source.substring(index, end);
      output.push(literal);
      index = end;
      let next: number = index;
      while (/\s/.test(source[next] ?? '') && next < source.length) { next++; }
      if (source[next] !== ':') { continue; }
      const key: string = JSON.parse(literal) as string;
      if (!WeiboJson.ID_FIELDS.includes(key)) { continue; }
      next++;
      while (/\s/.test(source[next] ?? '') && next < source.length) { next++; }
      const numeric: RegExpExecArray | null = /^-?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?/.exec(source.substring(next));
      if (numeric === null) { continue; }
      // 非整数 ID 不应被悄悄取整或四舍五入，交给 ID 校验拒绝。
      const token: string = numeric[0];
      output.push(source.substring(index, next));
      output.push('"' + token + '"');
      index = next + token.length;
    }
    return output.join('');
  }

  static id(value: string | number | undefined): string {
    if (typeof value === 'number') {
      return Number.isSafeInteger(value) && value >= 0 ? value.toString() : '';
    }
    if (typeof value !== 'string') { return ''; }
    // 网站同时使用数字 ID、短码及带前缀游标；禁止将数字小数/指数/负数当成业务 ID。
    if (/^-/.test(value) || /^\d+\.\d+(?:[eE][+-]?\d+)?$/.test(value) || /^\d+[eE][+-]?\d+$/.test(value)) { return ''; }
    return value.trim();
  }
}
