import { Result, SessionInfo, SessionSnapshot } from '../model/WeiboModels';
import { WeiboParser } from './WeiboParser';
import { WeiboSession } from './WeiboSession';
import { WeiboRepositoryContext } from './WeiboRepositoryContext';

export class WeiboSessionRepository {
  private readonly context: WeiboRepositoryContext;

  private readonly refresh: () => Promise<SessionSnapshot>;

  constructor(context: WeiboRepositoryContext, refresh: () => Promise<SessionSnapshot> =
    (): Promise<SessionSnapshot> => WeiboSession.refresh()) {
    this.context = context;
    this.refresh = refresh;
  }

  async session(): Promise<Result<SessionInfo>> {
    await this.refresh();
    const response: Result<string> = await this.context.client.get(WeiboSession.MOBILE_ORIGIN + '/api/config');
    if (!response.success || !response.data) {
      return Result.fail<SessionInfo>(response.message, response.authRequired,
        response.failureKind, response.statusCode, '', response.retryAfterMs);
    }
    try {
      return Result.ok<SessionInfo>(WeiboParser.parseSession(response.data));
    } catch (error) {
      return this.context.parseFailure<SessionInfo>('session.config', response.data);
    }
  }
}
