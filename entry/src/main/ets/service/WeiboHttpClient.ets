import { RateLimitPolicy } from './RateLimitPolicy';
import { MediaUrlPolicy } from './MediaUrlPolicy';
import { http } from '@kit.NetworkKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { ApiFailureKind, Result } from '../model/WeiboModels';
import { WeiboRequestPolicy } from './WeiboRequestPolicy';
import { WeiboSession } from './WeiboSession';
import { WeiboJson } from './WeiboJson';

const DOMAIN: number = 0x0000;
const TAG: string = 'WeiboHttp';

interface ApiErrorBody {
  ok?: number | string;
  msg?: string;
  message?: string;
  error?: string;
  error_code?: number | string;
  url?: string;
}

class ApiFailureInfo {
  readonly kind: ApiFailureKind;
  readonly message: string;

  constructor(kind: ApiFailureKind = ApiFailureKind.NONE, message: string = '') {
    this.kind = kind;
    this.message = message;
  }
}

class SessionCredentials {
  readonly cookie: string;
  readonly csrf: string;

  constructor(cookie: string, csrf: string) {
    this.cookie = cookie;
    this.csrf = csrf;
  }
}

export class WeiboHttpClient {
  private readonly pendingReads: Map<string, Promise<Result<string>>> = new Map();
  private requestSequence: number = 0;
  private rateLimit: RateLimitPolicy = new RateLimitPolicy();
  private rateLimitOrigin: string = '';
  private rateLimitMessage: () => string = (): string => '';

  setRateLimitMessageProvider(provider: () => string): void { this.rateLimitMessage = provider; }

  private limited(url: string): Result<string> | undefined {
    const wait: number = this.rateLimit.remaining(Date.now());
    if (wait > 0) {
      hilog.warn(DOMAIN, TAG, 'rate limit: source=local endpoint=%{public}s trigger=%{public}s waitMs=%{public}d',
        this.safeEndpoint(url), this.rateLimitOrigin, wait);
    }
    return wait > 0 ? Result.fail<string>(this.rateLimitMessage(), false, ApiFailureKind.RATE_LIMITED,
      429, '', wait) : undefined;
  }

  // Only list reads opt in. Detail verification, session probes and writes always run independently.
  async sharedList(url: string, referer: string = ''): Promise<Result<string>> {
    const generation = WeiboSession.generation();
    const key = JSON.stringify([generation.toString(), referer, url]);
    const pending = this.pendingReads.get(key);
    const request = pending ?? this.get(url, referer);
    if (!pending) { this.pendingReads.set(key, request); }
    try {
      const response = await request;
      return generation === WeiboSession.generation() ? response :
        Result.fail<string>('', true, ApiFailureKind.AUTH_EXPIRED);
    } finally {
      if (this.pendingReads.get(key) === request) { this.pendingReads.delete(key); }
    }
  }

  async get(url: string, refererOverride: string = ''): Promise<Result<string>> {
    const limited: Result<string> | undefined = this.limited(url);
    if (limited !== undefined) { return limited; }
    return this.request(url, http.RequestMethod.GET, '', refererOverride);
  }

  async post(url: string, body: string, refererOverride: string = ''): Promise<Result<string>> {
    const limited: Result<string> | undefined = this.limited(url);
    if (limited !== undefined) { return limited; }
    if (!WeiboSession.writesAllowed()) {
      return Result.fail<string>('', true, ApiFailureKind.AUTH_EXPIRED);
    }
    this.pendingReads.clear();
    try { return await this.request(url, http.RequestMethod.POST, body, refererOverride); }
    finally { this.pendingReads.clear(); }
  }

  async postMobilePicture(bytes: ArrayBuffer, fileName: string, contentType: string): Promise<Result<string>> {
    const limited: Result<string> | undefined = this.limited(WeiboSession.MOBILE_ORIGIN + '/api/statuses/uploadPic');
    if (limited !== undefined) { return limited; }
    if (!WeiboSession.writesAllowed()) {
      return Result.fail<string>('', true, ApiFailureKind.AUTH_EXPIRED);
    }
    const url: string = WeiboSession.MOBILE_ORIGIN + '/api/statuses/uploadPic';
    const requestId: number = ++this.requestSequence;
    const generation: number = WeiboSession.generation();
    const credentials: SessionCredentials = await this.credentials(url, http.RequestMethod.POST);
    if (generation !== WeiboSession.generation() || !WeiboSession.writesAllowed()) {
      return Result.fail<string>('', true, ApiFailureKind.AUTH_EXPIRED);
    }
    const cooled: Result<string> | undefined = this.limited(url);
    if (cooled !== undefined) { return cooled; }
    const request: http.HttpRequest = http.createHttp();
    const formData: http.MultiFormData[] = [
      { name: 'type', contentType: 'text/plain', data: 'json' },
      { name: '_spr', contentType: 'text/plain', data: 'screen:412x915' },
      { name: 'st', contentType: 'text/plain', data: credentials.csrf },
      { name: 'pic', contentType: contentType, remoteFileName: fileName, data: bytes }
    ];
    const options: http.HttpRequestOptions = {
      method: http.RequestMethod.POST,
      usingProtocol: http.HttpProtocol.HTTP1_1,
      expectDataType: http.HttpDataType.STRING,
      connectTimeout: 15000,
      readTimeout: 30000,
      usingCache: false,
      header: {
        'accept': 'application/json, text/plain, */*',
        'accept-language': 'zh-CN,zh;q=0.9',
        'cache-control': 'no-cache',
        'content-type': 'multipart/form-data',
        'cookie': credentials.cookie,
        'mweibo-pwa': '1',
        'origin': WeiboSession.MOBILE_ORIGIN,
        'pragma': 'no-cache',
        'referer': WeiboSession.MOBILE_ORIGIN + '/compose/',
        'sec-fetch-dest': 'empty',
        'sec-fetch-mode': 'cors',
        'sec-fetch-site': 'same-origin',
        'user-agent': 'Mozilla/5.0 (Linux; HarmonyOS; Mobile) AppleWebKit/537.36 Mobile Safari/537.36',
        'x-requested-with': 'XMLHttpRequest',
        'x-xsrf-token': credentials.csrf
      },
      multiFormDataList: formData
    };
    hilog.info(DOMAIN, TAG, 'request start: id=%{public}d method=POST endpoint=%{public}s cookie=%{public}s csrf=%{public}s',
      requestId, this.safeEndpoint(url), credentials.cookie.length > 0 ? 'yes' : 'no',
      credentials.csrf.length > 0 ? 'yes' : 'no');
    try {
      const response: http.HttpResponse = await request.request(url, options);
      return this.responseResult(requestId, response, this.safeEndpoint(url));
    } catch (error) {
      const businessError: BusinessError = error as BusinessError;
      hilog.error(DOMAIN, TAG, 'request exception: id=%{public}d code=%{public}d', requestId, businessError.code);
      return Result.fail<string>('', false, ApiFailureKind.NETWORK);
    } finally {
      request.destroy();
    }
  }

  async postDesktopPicture(bytes: ArrayBuffer, contentType: string): Promise<Result<string>> {
    const limited: Result<string> | undefined = this.limited('https://picupload.weibo.com/interface/pic_upload.php');
    if (limited !== undefined) { return limited; }
    if (!WeiboSession.writesAllowed()) {
      return Result.fail<string>('', true, ApiFailureKind.AUTH_EXPIRED);
    }
    const url: string = 'https://picupload.weibo.com/interface/pic_upload.php' +
      '?app=miniblog&data=1&s=json&pri=null&file_source=1&mime=' + encodeURIComponent(contentType);
    const requestId: number = ++this.requestSequence;
    const generation: number = WeiboSession.generation();
    const credentials: SessionCredentials = await this.credentials(url, http.RequestMethod.POST);
    if (generation !== WeiboSession.generation() || !WeiboSession.writesAllowed()) {
      return Result.fail<string>('', true, ApiFailureKind.AUTH_EXPIRED);
    }
    const cooled: Result<string> | undefined = this.limited(url);
    if (cooled !== undefined) { return cooled; }
    const request: http.HttpRequest = http.createHttp();
    const options: http.HttpRequestOptions = {
      method: http.RequestMethod.POST,
      usingProtocol: http.HttpProtocol.HTTP1_1,
      expectDataType: http.HttpDataType.STRING,
      connectTimeout: 15000,
      readTimeout: 60000,
      usingCache: false,
      header: {
        'accept': '*/*',
        'content-type': contentType,
        'cookie': credentials.cookie,
        'origin': WeiboSession.DESKTOP_ORIGIN,
        'referer': WeiboSession.DESKTOP_ORIGIN + '/',
        'user-agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 ' +
          '(KHTML, like Gecko) Chrome/132.0.0.0 Safari/537.36'
      },
      extraData: bytes
    };
    hilog.info(DOMAIN, TAG,
      'request start: id=%{public}d method=POST endpoint=%{public}s cookie=%{public}s animated=yes bytes=%{public}d',
      requestId, this.safeEndpoint(url), credentials.cookie.length > 0 ? 'yes' : 'no', bytes.byteLength);
    try {
      const response: http.HttpResponse = await request.request(url, options);
      return this.responseResult(requestId, response, this.safeEndpoint(url));
    } catch (error) {
      const businessError: BusinessError = error as BusinessError;
      hilog.error(DOMAIN, TAG, 'request exception: id=%{public}d code=%{public}d', requestId, businessError.code);
      return Result.fail<string>('', false, ApiFailureKind.NETWORK);
    } finally {
      request.destroy();
    }
  }

  private async request(url: string, method: http.RequestMethod, body: string,
    refererOverride: string): Promise<Result<string>> {
    const requestId: number = ++this.requestSequence;
    const generation: number = WeiboSession.generation();
    const credentials: SessionCredentials = await this.credentials(url, method);
    if (generation !== WeiboSession.generation() ||
      method === http.RequestMethod.POST && !WeiboSession.writesAllowed()) {
      return Result.fail<string>('', true, ApiFailureKind.AUTH_EXPIRED);
    }
    const cooled: Result<string> | undefined = this.limited(url);
    if (cooled !== undefined) { return cooled; }
    const request: http.HttpRequest = http.createHttp();
    const requestBody: string = method === http.RequestMethod.POST && url.startsWith(WeiboSession.MOBILE_ORIGIN) ?
      WeiboRequestPolicy.withCsrf(body, credentials.csrf) : body;
    const endpoint: string = this.safeEndpoint(url);
    const options: http.HttpRequestOptions = this.options(method, requestBody, credentials.cookie,
      credentials.csrf, url, refererOverride);
    hilog.info(DOMAIN, TAG, 'request start: id=%{public}d method=%{public}s endpoint=%{public}s cookie=%{public}s csrf=%{public}s',
      requestId, method === http.RequestMethod.POST ? 'POST' : 'GET', endpoint,
      credentials.cookie.length > 0 ? 'yes' : 'no', credentials.csrf.length > 0 ? 'yes' : 'no');
    try {
      const response: http.HttpResponse = await request.request(url, options);
      return this.responseResult(requestId, response, this.safeEndpoint(url));
    } catch (error) {
      const businessError: BusinessError = error as BusinessError;
      hilog.error(DOMAIN, TAG, 'request exception: id=%{public}d code=%{public}d', requestId, businessError.code);
      return Result.fail<string>('', false, ApiFailureKind.NETWORK);
    } finally {
      request.destroy();
    }
  }

  protected responseResult(requestId: number, response: http.HttpResponse, endpoint: string): Result<string> {
    const raw: string = response.result as string;
    const content: string = endpoint.endsWith('/api/statuses/uploadPic') || endpoint.endsWith('/interface/pic_upload.php') ?
      WeiboJson.objectContent(raw) : raw;
    const api: ApiFailureInfo = this.apiFailure(content);
    if (api.kind === ApiFailureKind.RATE_LIMITED || RateLimitPolicy.isLimited(response.responseCode, api.message)) {
      const wait: number = this.rateLimit.observe(api.kind === ApiFailureKind.RATE_LIMITED ? 429 : response.responseCode, api.message,
        MediaUrlPolicy.header(response.header, 'retry-after'), Date.now());
      this.rateLimitOrigin = endpoint;
      hilog.warn(DOMAIN, TAG, 'rate limit: source=server id=%{public}d endpoint=%{public}s status=%{public}d waitMs=%{public}d',
        requestId, endpoint, response.responseCode, wait);
      return Result.fail<string>(this.rateLimitMessage() || api.message, false, ApiFailureKind.RATE_LIMITED,
        response.responseCode, '', wait);
    }
    return this.contentResult(requestId, response.responseCode, content);
  }

  protected contentResult(requestId: number, statusCode: number, content: string): Result<string> {
    hilog.info(DOMAIN, TAG, 'request end: id=%{public}d status=%{public}d bytes=%{public}d',
      requestId, statusCode, content.length);
    if (statusCode === 401) {
      this.logFailure(requestId, statusCode, ApiFailureKind.AUTH_EXPIRED);
      return Result.fail<string>('', true, ApiFailureKind.AUTH_EXPIRED, statusCode);
    }
    if (statusCode === 403) {
      const forbidden: ApiFailureInfo = this.apiFailure(content);
      const failureKind: ApiFailureKind = forbidden.kind === ApiFailureKind.NONE ?
        ApiFailureKind.HTTP_STATUS : forbidden.kind;
      this.logFailure(requestId, statusCode, failureKind);
      return Result.fail<string>(forbidden.message, failureKind === ApiFailureKind.AUTH_EXPIRED,
        failureKind, statusCode);
    }
    if (statusCode < 200 || statusCode >= 300) {
      this.logFailure(requestId, statusCode, ApiFailureKind.HTTP_STATUS);
      return Result.fail<string>('', false, ApiFailureKind.HTTP_STATUS, statusCode);
    }
    const apiFailure: ApiFailureInfo = this.apiFailure(content);
    if (apiFailure.kind !== ApiFailureKind.NONE) {
      this.logFailure(requestId, statusCode, apiFailure.kind);
      return Result.fail<string>(apiFailure.message, apiFailure.kind === ApiFailureKind.AUTH_EXPIRED,
        apiFailure.kind, statusCode);
    }
    return Result.ok<string>(content);
  }

  private logFailure(requestId: number, statusCode: number, kind: ApiFailureKind): void {
    hilog.warn(DOMAIN, TAG,
      'request diagnostic: id=%{public}d status=%{public}d failureKind=%{public}d',
      requestId, statusCode, kind);
  }

  private options(method: http.RequestMethod, body: string, cookie: string, csrf: string,
    url: string, refererOverride: string): http.HttpRequestOptions {
    if (url.startsWith(WeiboSession.API_ORIGIN)) {
      const apiOptions: http.HttpRequestOptions = {
        method: method,
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: 15000,
        readTimeout: 20000,
        usingCache: false,
        header: {
          'accept': 'application/json, text/plain, */*',
          'accept-language': 'zh-CN,zh;q=0.9',
          'cache-control': 'no-cache',
          'content-type': 'application/x-www-form-urlencoded',
          'cookie': cookie,
          'origin': WeiboSession.API_ORIGIN,
          'pragma': 'no-cache',
          'referer': refererOverride.length > 0 ? refererOverride : WeiboSession.API_ORIGIN + '/chat/',
          'sec-fetch-dest': 'empty',
          'sec-fetch-mode': 'cors',
          'sec-fetch-site': 'same-origin',
          'user-agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 ' +
            '(KHTML, like Gecko) Chrome/132.0.0.0 Safari/537.36',
          'X-Requested-With': 'XMLHttpRequest'
        }
      };
      if (body.length > 0) {
        apiOptions.extraData = body;
      }
      return apiOptions;
    }
    if (url.startsWith(WeiboSession.DESKTOP_ORIGIN)) {
      const desktopOptions: http.HttpRequestOptions = {
        method: method,
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: 15000,
        readTimeout: 20000,
        usingCache: false,
        header: {
          'accept': 'application/json, text/plain, */*',
          'accept-language': 'zh-CN,zh;q=0.9',
          'cache-control': 'no-cache',
          'client-version': 'v2.47.25',
          'content-type': 'application/x-www-form-urlencoded',
          'cookie': cookie,
          'origin': WeiboSession.DESKTOP_ORIGIN,
          'pragma': 'no-cache',
          'referer': refererOverride.length > 0 ? refererOverride : WeiboSession.DESKTOP_ORIGIN + '/',
          'sec-fetch-dest': 'empty',
          'sec-fetch-mode': 'cors',
          'sec-fetch-site': 'same-origin',
          'server-version': 'v2025.01.23.1',
          'user-agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 ' +
            '(KHTML, like Gecko) Chrome/132.0.0.0 Safari/537.36',
          'X-Requested-With': 'XMLHttpRequest',
          'X-XSRF-TOKEN': csrf,
          'X-CSRF-TOKEN': csrf
        }
      };
      if (body.length > 0) {
        desktopOptions.extraData = body;
      }
      return desktopOptions;
    }
    const options: http.HttpRequestOptions = {
      method: method,
      expectDataType: http.HttpDataType.STRING,
      connectTimeout: 15000,
      readTimeout: 20000,
      usingCache: false,
      header: {
        'Accept': 'application/json, text/plain, */*',
        'Content-Type': 'application/x-www-form-urlencoded; charset=UTF-8',
        'Cookie': cookie,
        'Origin': WeiboRequestPolicy.origin(url),
        'Referer': refererOverride.length > 0 ? refererOverride : this.referer(url),
        'User-Agent': 'Mozilla/5.0 (Linux; HarmonyOS; Mobile) AppleWebKit/537.36 Mobile Safari/537.36',
        'MWeibo-Pwa': '1',
        'X-Requested-With': 'XMLHttpRequest',
        'X-XSRF-TOKEN': csrf,
        'X-CSRF-TOKEN': csrf
      }
    };
    if (body.length > 0) {
      options.extraData = body;
    }
    return options;
  }

  private async credentials(url: string, method: http.RequestMethod): Promise<SessionCredentials> {
    const generation: number = WeiboSession.generation();
    let cookie: string = await WeiboSession.cookieFor(url);
    let csrf: string = this.csrfFromCookie(cookie);
    if (csrf.length === 0) {
      csrf = await WeiboSession.csrfToken();
    }
    if (method === http.RequestMethod.POST && url.startsWith(WeiboSession.DESKTOP_ORIGIN)) {
      cookie = WeiboRequestPolicy.replaceCookie(cookie, 'XSRF-TOKEN', csrf);
      return new SessionCredentials(cookie, csrf);
    }
    if (method !== http.RequestMethod.POST || !url.startsWith(WeiboSession.MOBILE_ORIGIN)) {
      return new SessionCredentials(cookie, csrf);
    }
    // 保留官方网页登录产生的会话/浏览器标识，只同步服务端下发的 CSRF。
    const rawToken: string = await this.refreshCsrfCookie(cookie);
    if (rawToken.length === 0) {
      return new SessionCredentials(cookie, csrf);
    }
    cookie = WeiboRequestPolicy.replaceCookie(cookie, 'XSRF-TOKEN', rawToken);
    try {
      csrf = decodeURIComponent(rawToken);
    } catch (error) {
      csrf = rawToken;
    }
    await WeiboSession.storeCsrfCookie(rawToken, generation);
    return new SessionCredentials(cookie, csrf);
  }

  private csrfFromCookie(cookie: string): string {
    let rawToken: string = WeiboRequestPolicy.cookieValue(cookie, 'XSRF-TOKEN');
    if (rawToken.length === 0) {
      rawToken = WeiboRequestPolicy.cookieValue(cookie, 'X-CSRF-TOKEN');
    }
    try {
      return decodeURIComponent(rawToken);
    } catch (error) {
      return rawToken;
    }
  }

  private async refreshCsrfCookie(cookie: string): Promise<string> {
    if (this.limited(WeiboSession.MOBILE_ORIGIN + '/') !== undefined) { return ''; }
    const request: http.HttpRequest = http.createHttp();
    const options: http.HttpRequestOptions = {
      method: http.RequestMethod.GET,
      expectDataType: http.HttpDataType.STRING,
      connectTimeout: 15000,
      readTimeout: 20000,
      usingCache: false,
      header: {
        'Accept': 'text/html,application/xhtml+xml,application/json;q=0.9,*/*;q=0.8',
        'Cookie': cookie,
        'Referer': WeiboSession.MOBILE_ORIGIN + '/',
        'User-Agent': 'Mozilla/5.0 (Linux; HarmonyOS; Mobile) AppleWebKit/537.36 Mobile Safari/537.36'
      }
    };
    try {
      const response: http.HttpResponse = await request.request(
        WeiboSession.MOBILE_ORIGIN + '/api/config', options);
      const content: string = response.result as string;
      const responseToken: string = WeiboRequestPolicy.cookieValue(response.cookies, 'XSRF-TOKEN');
      const token: string = responseToken.length > 0 ? responseToken :
        WeiboRequestPolicy.csrfTokenFromConfig(content);
      hilog.info(DOMAIN, TAG, 'csrf refresh: status=%{public}d token=%{public}s',
        response.responseCode, token.length > 0 ? 'yes' : 'no');
      return token;
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'csrf refresh failed');
      return '';
    } finally {
      request.destroy();
    }
  }

  private apiFailure(content: string): ApiFailureInfo {
    try {
      const body: ApiErrorBody = JSON.parse(content) as ApiErrorBody;
      const ok: number | undefined = this.numericCode(body.ok);
      const errorCode: number | undefined = this.numericCode(body.error_code);
      if ((body.ok !== undefined && ok === undefined) ||
        (body.error_code !== undefined && errorCode === undefined)) {
        return new ApiFailureInfo(ApiFailureKind.PARSE);
      }
      // 移动端也以负数 ok 拒绝请求，不能将其作为成功响应交给列表 Parser。
      const rejected: boolean = ok !== undefined && ok <= 0;
      if (!rejected && body.error_code === undefined && body.error === undefined) {
        return new ApiFailureInfo();
      }
      const rawMessage: string = body.msg ?? body.message ?? body.error ?? '';
      const message: string = typeof rawMessage === 'string' ? this.safeMessage(rawMessage) : '';
      const lowered: string = message.toLowerCase();
      if (RateLimitPolicy.isLimited(0, message, errorCode ?? 0)) {
        return new ApiFailureInfo(ApiFailureKind.RATE_LIMITED, message);
      }
      const officialSignIn: boolean = ok === -100 &&
        /^https:\/\/(?:passport\.weibo\.cn\/signin\/|passport\.weibo\.com\/sso\/signin(?:[/?#]|$))/i.test(body.url ?? '');
      if (officialSignIn || errorCode === 21301 || errorCode === 21327 ||
        message.includes('登录') || lowered.includes('login') || lowered.includes('token')) {
        return new ApiFailureInfo(ApiFailureKind.AUTH_EXPIRED, message);
      }
      hilog.warn(DOMAIN, TAG, 'api rejected request: code=%{public}d', errorCode ?? ok ?? 0);
      return new ApiFailureInfo(ApiFailureKind.API_REJECTED, message);
    } catch (error) {
      return new ApiFailureInfo();
    }
  }

  private numericCode(value: number | string | undefined): number | undefined {
    if (typeof value === 'number') { return Number.isFinite(value) ? value : undefined; }
    if (typeof value === 'string' && /^-?\d+$/.test(value)) {
      const parsed: number = Number(value);
      return Number.isFinite(parsed) ? parsed : undefined;
    }
    return undefined;
  }

  private safeMessage(message: string): string {
    const trimmed: string = message.trim();
    return trimmed.length > 200 ? trimmed.substring(0, 200) : trimmed;
  }

  private referer(url: string): string {
    if (url.startsWith(WeiboSession.DESKTOP_ORIGIN)) {
      return WeiboSession.DESKTOP_ORIGIN + '/';
    }
    return WeiboSession.MOBILE_ORIGIN + '/';
  }

  private safeEndpoint(url: string): string {
    const queryIndex: number = url.indexOf('?');
    return queryIndex >= 0 ? url.substring(0, queryIndex) : url;
  }
}

export const weiboHttpClient: WeiboHttpClient = new WeiboHttpClient();
