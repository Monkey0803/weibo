import { PostInteractionStore } from './PostInteractionStore';
import { accountManager } from './AccountManager';
import { WeiboWriteOperation, WriteOperationGuard } from './WriteOperationGuard';
import { ApiFailureKind, Result } from '../model/WeiboModels';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { WeiboHttpClient } from './WeiboHttpClient';
import { WeiboParser } from './WeiboParser';
import { WeiboResponseDiagnostics } from './WeiboResponseDiagnostics';
import { WeiboSession } from './WeiboSession';
import { WeiboWriteRequest } from './WeiboRequestPolicy';

const REPOSITORY_DOMAIN: number = 0x0000;
const REPOSITORY_TAG: string = 'WeiboRepo';

/** 每个门面唯一的依赖容器；业务仓库共享传输、互动状态与写操作保护，不创建新单例。 */
export class WeiboRepositoryContext {
  static stopsReadFallback<T>(result: Result<T>): boolean {
    return !result.success && (result.authRequired ||
      [ApiFailureKind.AUTH_EXPIRED, ApiFailureKind.NO_COOKIE, ApiFailureKind.RATE_LIMITED,
        ApiFailureKind.NETWORK].includes(result.failureKind) || [401, 403, 429, 432].includes(result.statusCode));
  }

  readonly client: WeiboHttpClient;
  readonly interactions: PostInteractionStore;
  readonly writeGuard: WriteOperationGuard;

  constructor(client: WeiboHttpClient, guard: WriteOperationGuard, interactions: PostInteractionStore) {
    this.client = client;
    this.writeGuard = guard;
    this.interactions = interactions;
  }

  write<T>(operation: WeiboWriteOperation, action: () => Promise<Result<T>>): Promise<Result<T>> {
    const generation: number = WeiboSession.generation();
    return this.writeGuard.run<T>(operation, action,
      (): boolean => generation === WeiboSession.generation() && operation.accountId === accountManager.activeUserId);
  }

  async mutate(request: WeiboWriteRequest): Promise<Result<boolean>> {
    return this.mutateAt(WeiboSession.MOBILE_ORIGIN, request.path, request.body, request.referer);
  }

  async mutateAt(origin: string, path: string, body: string,
    referer: string = ''): Promise<Result<boolean>> {
    const response: Result<string> = await this.client.post(origin + path, body, referer);
    if (!response.success || !response.data) {
      return Result.fail<boolean>(response.message, response.authRequired,
        response.success ? ApiFailureKind.PARSE : response.failureKind, response.statusCode, '', response.retryAfterMs);
    }
    try {
      if (WeiboParser.isSuccessfulMutation(response.data)) {
        return Result.ok<boolean>(true);
      }
      this.logResponseDrift('mutation' + path, response.data, 'UNEXPECTED_RESULT');
      return Result.fail<boolean>('', false, ApiFailureKind.PARSE);
    } catch (error) {
      return this.parseFailure<boolean>('mutation' + path, response.data);
    }
  }

  parseFailure<T>(operation: string, content: string): Result<T> {
    this.logResponseDrift(operation, content, 'PARSE_FAILED');
    return Result.fail<T>('', false, ApiFailureKind.PARSE);
  }

  logResponseDrift(operation: string, content: string, code: string): void {
    hilog.error(REPOSITORY_DOMAIN, REPOSITORY_TAG,
      'response diagnostic: code=%{public}s operation=%{public}s shape=%{public}s',
      code, operation, WeiboResponseDiagnostics.fingerprint(content));
  }

  logResponseShape(operation: string, content: string): void {
    hilog.info(REPOSITORY_DOMAIN, REPOSITORY_TAG,
      'response shape: operation=%{public}s shape=%{public}s',
      operation, WeiboResponseDiagnostics.fingerprint(content));
  }
}
