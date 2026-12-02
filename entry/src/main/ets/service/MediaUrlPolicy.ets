import { url } from '@kit.ArkTS';
import { SessionCookiePolicy } from './SessionCookiePolicy';

export class MediaUrlPolicy {
  static https(value: string): string {
    if (value.startsWith('//')) { value = 'https:' + value; }
    if (!/^https:\/\//i.test(value) || /[\s\\]/.test(value)) { return ''; }
    try {
      const parsed: url.URL = new url.URL(value);
      return parsed.protocol.toLowerCase() === 'https:' && parsed.hostname.length > 0 &&
        parsed.username.length === 0 && parsed.password.length === 0 ? parsed.toString() : '';
    } catch (error) { return ''; }
  }

  static first(values: string[]): string {
    return values.map((value: string): string => MediaUrlPolicy.https(value))
      .find((value: string): boolean => value.length > 0) ?? '';
  }

  static credentialUrl(value: string): string {
    const safe: string = MediaUrlPolicy.https(value);
    if (safe.length === 0) { return ''; }
    const parsed: url.URL = new url.URL(safe);
    return SessionCookiePolicy.isWeiboDomain(parsed.hostname) &&
      (parsed.port.length === 0 || parsed.port === '443') ? safe : '';
  }

  static redirect(current: string, location: string): string {
    if (location.length === 0) { return ''; }
    try { return MediaUrlPolicy.https(new url.URL(location, current).toString()); }
    catch (error) { return ''; }
  }

  static header(headers: Object, name: string): string {
    if (!/^[a-z-]+$/i.test(name)) { return ''; }
    const serialized: string = JSON.stringify(headers);
    const pattern: RegExp = new RegExp('"' + name + '"\\s*:\\s*("(?:\\\\.|[^"\\\\])*"|\\[[^\\]]*\\]|[0-9]+)', 'i');
    const match: RegExpExecArray | null = pattern.exec(serialized);
    if (match === null) { return ''; }
    try {
      const value: Object = JSON.parse(match[1]) as Object;
      if (typeof value === 'string' || typeof value === 'number') { return value.toString(); }
      const values: string[] = value as string[];
      return values[0] ?? '';
    } catch (error) { return ''; }
  }
}
