import { util } from '@kit.ArkTS';
import { http } from '@kit.NetworkKit';
import { SecureMediaClient, SecureMediaResponse, secureMediaTransport } from './SecureMediaTransport';
import { ComposeAssistPage } from '../model/ComposeAssistModels';
import { ApiFailureKind, Result } from '../model/WeiboModels';
import { ComposeAssistLimits } from '../common/constants/ComposeAssistLimits';
import { ComposeAssistParser } from './ComposeAssistParser';
import { WeiboRepositoryContext } from './WeiboRepositoryContext';
import { WeiboSession } from './WeiboSession';
import { WeiboRequestPolicy } from './WeiboRequestPolicy';

/** Read-only compose helpers share the existing repository transport and account policy. */
export class WeiboComposeAssistRepository {
  private readonly context: WeiboRepositoryContext;
  private readonly publicClient: SecureMediaClient;
  constructor(context: WeiboRepositoryContext, publicClient: SecureMediaClient = new SecureMediaClient()) {
    this.context = context; this.publicClient = publicClient;
  }
  async searchComposeTopics(keyword: string, page: number): Promise<Result<ComposeAssistPage>> {
    const response: Result<string> = await this.context.client.get(WeiboSession.MOBILE_ORIGIN +
      WeiboRequestPolicy.searchPath(keyword, page, 38));
    if (!response.success || !response.data) {
      return Result.fail<ComposeAssistPage>(response.message, response.authRequired, response.failureKind,
        response.statusCode, '', response.retryAfterMs);
    }
    try { return Result.ok<ComposeAssistPage>(ComposeAssistParser.topics(response.data)); }
    catch (_) { return this.context.parseFailure<ComposeAssistPage>('compose.topics', response.data); }
  }
  async composeEmotions(): Promise<Result<ComposeAssistPage>> {
    let status: number = 0;
    const response: SecureMediaResponse | undefined = await secureMediaTransport.follow('https://h5.sinaimg.cn/m/emoticon/all.json',
      async (target: string, _cookie: string): Promise<SecureMediaResponse> => {
        // Public directory: never attach account cookies or CSRF, including after a redirect.
        const result: SecureMediaResponse = await this.publicClient.fetch(target, http.RequestMethod.GET, '', ComposeAssistLimits.CACHE_MAX_BYTES);
        status = result.status; return result;
      });
    if (response?.bytes === undefined) {
      return Result.fail<ComposeAssistPage>('', false, status >= 300 ? ApiFailureKind.HTTP_STATUS : ApiFailureKind.NETWORK, status);
    }
    try {
      const content: string = new util.TextDecoder().decodeToString(new Uint8Array(response.bytes));
      return Result.ok<ComposeAssistPage>(ComposeAssistParser.emotions(content));
    } catch (_) { return Result.fail<ComposeAssistPage>('', false, ApiFailureKind.PARSE); }
  }
}
