export class WeiboResponseDiagnostics {
  private static readonly MAX_DEPTH: number = 2;
  private static readonly MAX_KEYS: number = 12;
  private static readonly MAX_FINGERPRINT_LENGTH: number = 320;

  static fingerprint(content: string): string {
    try {
      const root: Object = JSON.parse(content) as Object;
      const fingerprint: string = WeiboResponseDiagnostics.describe(root, 0);
      return fingerprint.length > WeiboResponseDiagnostics.MAX_FINGERPRINT_LENGTH ?
        fingerprint.substring(0, WeiboResponseDiagnostics.MAX_FINGERPRINT_LENGTH) + '...' : fingerprint;
    } catch (error) {
      return 'non-json';
    }
  }

  private static describe(value: Object, depth: number): string {
    if (value === null) {
      return 'null';
    }
    if (Array.isArray(value)) {
      const items: Object[] = value as Object[];
      if (items.length === 0) {
        return 'array<empty>';
      }
      return depth >= WeiboResponseDiagnostics.MAX_DEPTH ? 'array' :
        'array<' + WeiboResponseDiagnostics.describe(items[0], depth + 1) + '>';
    }
    const valueType: string = typeof value;
    if (valueType !== 'object') {
      return valueType;
    }
    const record: Record<string, Object> = value as Record<string, Object>;
    const keys: string[] = Object.keys(record).sort();
    if (keys.length === 0) {
      return 'object{}';
    }
    const visibleKeys: string[] = keys.slice(0, WeiboResponseDiagnostics.MAX_KEYS);
    const entries: string[] = visibleKeys.map((key: string): string => {
      const safeKey: string = WeiboResponseDiagnostics.safeKey(key);
      if (depth >= WeiboResponseDiagnostics.MAX_DEPTH) {
        return safeKey;
      }
      return safeKey + ':' + WeiboResponseDiagnostics.describe(record[key], depth + 1);
    });
    const remainder: string = keys.length > visibleKeys.length ? ',+' +
      (keys.length - visibleKeys.length).toString() : '';
    return 'object{' + entries.join(',') + remainder + '}';
  }

  private static safeKey(key: string): string {
    const normalized: string = key.replace(/[^A-Za-z0-9_.-]/g, '?');
    return normalized.length > 40 ? normalized.substring(0, 40) + '...' : normalized;
  }
}
