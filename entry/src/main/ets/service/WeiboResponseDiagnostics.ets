export class WeiboResponseDiagnostics {
  private static readonly MAX_DEPTH: number = 2;
  private static readonly MAX_KEYS: number = 12;
  private static readonly MAX_FINGERPRINT_LENGTH: number = 320;

  static fingerprint(content: string): string {
    try {
      const root: Object = JSON.parse(content) as Object;
      const fingerprint: string = WeiboResponseDiagnostics.describe(root, 0, content, 0);
      return fingerprint.length > WeiboResponseDiagnostics.MAX_FINGERPRINT_LENGTH ?
        fingerprint.substring(0, WeiboResponseDiagnostics.MAX_FINGERPRINT_LENGTH) + '...' : fingerprint;
    } catch (error) {
      return 'non-json';
    }
  }

  private static describe(value: Object, depth: number, source: string, offset: number): string {
    if (value === null) {
      return 'null';
    }
    if (Array.isArray(value)) {
      const items: Object[] = value as Object[];
      if (items.length === 0) {
        return 'array<empty>';
      }
      return depth >= WeiboResponseDiagnostics.MAX_DEPTH ? 'array' :
        'array<' + WeiboResponseDiagnostics.describe(items[0], depth + 1, source,
          WeiboResponseDiagnostics.skipSpace(source, WeiboResponseDiagnostics.skipSpace(source, offset) + 1)) + '>';
    }
    const valueType: string = typeof value;
    if (valueType !== 'object') {
      return valueType;
    }
    const record: Record<string, Object> = value as Record<string, Object>;
    const properties: Map<string, number> = WeiboResponseDiagnostics.objectProperties(source, offset);
    const keys: string[] = Array.from(properties.keys()).sort();
    if (keys.length === 0) {
      return 'object{}';
    }
    const visibleKeys: string[] = keys.slice(0, WeiboResponseDiagnostics.MAX_KEYS);
    const entries: string[] = visibleKeys.map((key: string): string => {
      const safeKey: string = WeiboResponseDiagnostics.safeKey(key);
      if (depth >= WeiboResponseDiagnostics.MAX_DEPTH) {
        return safeKey;
      }
      return safeKey + ':' + WeiboResponseDiagnostics.describe(record[key], depth + 1, source, properties.get(key) ?? 0);
    });
    const remainder: string = keys.length > visibleKeys.length ? ',+' +
      (keys.length - visibleKeys.length).toString() : '';
    return 'object{' + entries.join(',') + remainder + '}';
  }

  private static skipSpace(source: string, offset: number): number {
    let index: number = offset;
    while (index < source.length && /\s/.test(source[index])) { index++; }
    return index;
  }

  /** 仅扫描已由 JSON.parse 验证的原文，不再次递归序列化深层子树。重复键保留最后值的位置。 */
  private static objectProperties(source: string, offset: number): Map<string, number> {
    const tokens: RegExp = /"(?:\\.|[^"\\])*"|[{}\[\]]/g;
    tokens.lastIndex = offset;
    const properties: Map<string, number> = new Map<string, number>();
    let depth: number = 0;
    let token: RegExpExecArray | null = tokens.exec(source);
    while (token !== null) {
      const literal: string = token[0];
      if (literal === '{' || literal === '[') { depth++; }
      else if (literal === '}' || literal === ']') {
        depth--;
        if (depth === 0) { break; }
      } else if (depth === 1) {
        const next: number = WeiboResponseDiagnostics.skipSpace(source, tokens.lastIndex);
        if (source[next] === ':') {
          properties.set(JSON.parse(literal) as string, WeiboResponseDiagnostics.skipSpace(source, next + 1));
        }
      }
      token = tokens.exec(source);
    }
    return properties;
  }

  private static safeKey(key: string): string {
    const normalized: string = key.replace(/[^A-Za-z0-9_.-]/g, '?');
    return normalized.length > 40 ? normalized.substring(0, 40) + '...' : normalized;
  }
}
