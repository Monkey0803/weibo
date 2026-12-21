import { MediaRequestCancellation } from './MediaRequestCancellation';
import { http } from '@kit.NetworkKit';
import { MediaUrlPolicy } from './MediaUrlPolicy';
import { WeiboSession } from './WeiboSession';

export class SecureMediaResponse {
  readonly status: number;
  readonly bytes: ArrayBuffer | undefined;
  readonly location: string;
  constructor(status: number, bytes?: ArrayBuffer, location: string = '') {
    this.status = status; this.bytes = bytes; this.location = location;
  }
}

export class SecureMediaClient {
  async fetch(url: string, method: http.RequestMethod, cookie: string, maxBytes: number,
    cancellation?: MediaRequestCancellation): Promise<SecureMediaResponse> {
    try {
      if (cancellation?.cancelled) { return new SecureMediaResponse(0); }
      const request: http.HttpRequest = http.createHttp();
      let destroyed: boolean = false;
      const stop = (): void => {
        if (!destroyed) { destroyed = true; request.destroy(); }
      };
      const unsubscribe: () => void = cancellation?.onCancel(stop) ?? ((): void => {});
      try {
        const options: http.HttpRequestOptions = {
          method: method, expectDataType: http.HttpDataType.ARRAY_BUFFER, maxRedirects: 0,
          maxLimit: maxBytes, connectTimeout: 10000, readTimeout: 30000, usingCache: false,
          header: { 'Cookie': cookie, 'Referer': WeiboSession.MOBILE_ORIGIN + '/',
            'User-Agent': 'Mozilla/5.0 (Linux; HarmonyOS; Mobile) AppleWebKit/537.36 Mobile Safari/537.36' }
        };
        const work: Promise<SecureMediaResponse> = request.request(url, options).then(
          (response: http.HttpResponse): SecureMediaResponse => new SecureMediaResponse(response.responseCode,
            response.resultType === http.HttpDataType.ARRAY_BUFFER ? response.result as ArrayBuffer : undefined,
            MediaUrlPolicy.header(response.header, 'location')));
        return cancellation === undefined ? await work : await cancellation.race<SecureMediaResponse>(work, new SecureMediaResponse(0));
      } finally { unsubscribe(); stop(); }
    } catch (error) {
      console.error('SecureMediaTransport.fetch failed');
      throw error as Error;
    }
  }
}

/** 每跳单独校验 HTTPS 并重新决定凭据；原生自动跳转始终关闭。 */
export class SecureMediaTransport {
  private readonly client: SecureMediaClient;
  private readonly cookieFor: (url: string) => Promise<string>;
  constructor(client: SecureMediaClient = new SecureMediaClient(),
    cookieFor: (url: string) => Promise<string> = (url: string): Promise<string> => WeiboSession.cookieFor(url)) {
    this.client = client; this.cookieFor = cookieFor;
  }

  follow(url: string, action: (url: string, cookie: string) => Promise<SecureMediaResponse>,
    cancellation?: MediaRequestCancellation): Promise<SecureMediaResponse | undefined> {
    return this.followRedirects(url, action, WeiboSession.generation(), cancellation);
  }

  followPublic(url: string, action: (url: string) => Promise<SecureMediaResponse>,
    cancellation?: MediaRequestCancellation): Promise<SecureMediaResponse | undefined> {
    return this.followRedirects(url, (target: string, _cookie: string): Promise<SecureMediaResponse> => action(target),
      undefined, cancellation);
  }

  private async followRedirects(url: string, action: (url: string, cookie: string) => Promise<SecureMediaResponse>,
    generation?: number, cancellation?: MediaRequestCancellation): Promise<SecureMediaResponse | undefined> {
    let current: string = MediaUrlPolicy.https(url);
    const visited: Set<string> = new Set<string>();
    try {
      for (let hop: number = 0; hop <= 5 && current.length > 0; hop++) {
        if (cancellation?.cancelled || visited.has(current)) { return undefined; }
        visited.add(current);
        const credentialUrl: string = generation === undefined ? '' : MediaUrlPolicy.credentialUrl(current);
        const cookie: string = credentialUrl.length > 0 ? await this.cookieFor(credentialUrl) : '';
        if (cancellation?.cancelled || (generation !== undefined && generation !== WeiboSession.generation())) { return undefined; }
        const response: SecureMediaResponse = await action(current, cookie);
        if (cancellation?.cancelled || (generation !== undefined && generation !== WeiboSession.generation())) { return undefined; }
        if (response.status >= 200 && response.status < 300) {
          return new SecureMediaResponse(response.status, response.bytes, current);
        }
        if (![301, 302, 303, 307, 308].includes(response.status)) { return undefined; }
        current = MediaUrlPolicy.redirect(current, response.location);
      }
    } catch (error) { return undefined; }
    return undefined;
  }

  async download(url: string, maxBytes: number, cancellation?: MediaRequestCancellation): Promise<ArrayBuffer | undefined> {
    return (await this.follow(url, (target: string, cookie: string): Promise<SecureMediaResponse> =>
      this.client.fetch(target, http.RequestMethod.GET, cookie, maxBytes, cancellation), cancellation))?.bytes;
  }


}

export const secureMediaTransport: SecureMediaTransport = new SecureMediaTransport();
