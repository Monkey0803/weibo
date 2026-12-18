import { accountManager } from './AccountManager';
import { WeiboWriteOperation } from './WriteOperationGuard';
import { PageResult, Result, WeiboUser } from '../model/WeiboModels';
import { WeiboParser } from './WeiboParser';
import { WeiboSession } from './WeiboSession';
import { WeiboRequestPolicy } from './WeiboRequestPolicy';
import { WeiboRepositoryContext } from './WeiboRepositoryContext';

export class WeiboUserRepository {
  private readonly context: WeiboRepositoryContext;

  constructor(context: WeiboRepositoryContext) { this.context = context; }

  async searchUsers(keyword: string, page: number): Promise<Result<PageResult<WeiboUser>>> {
    const response: Result<string> = await this.context.client.get(WeiboSession.MOBILE_ORIGIN +
      WeiboRequestPolicy.searchPath(keyword, page, 3));
    if (!response.success || !response.data) {
      return Result.fail<PageResult<WeiboUser>>(response.message, response.authRequired,
        response.failureKind, response.statusCode, '', response.retryAfterMs);
    }
    try { return Result.ok<PageResult<WeiboUser>>(WeiboParser.parseSearchUsers(response.data)); }
    catch (_) { return this.context.parseFailure<PageResult<WeiboUser>>('search.users', response.data); }
  }

  async profile(userId: string): Promise<Result<WeiboUser>> {
    const url: string = WeiboSession.MOBILE_ORIGIN + '/api/container/getIndex?type=uid&value=' +
      encodeURIComponent(userId) + '&containerid=100505' + encodeURIComponent(userId);
    const response: Result<string> = await this.context.client.get(url);
    if (!response.success || !response.data) {
      return Result.fail<WeiboUser>(response.message, response.authRequired,
        response.failureKind, response.statusCode, '', response.retryAfterMs);
    }
    let user: WeiboUser;
    try {
      user = WeiboParser.parseUser(response.data);
      if (user.id.length === 0) { return this.context.parseFailure<WeiboUser>('profile.summary', response.data); }
    } catch (error) {
      return this.context.parseFailure<WeiboUser>('profile.summary', response.data);
    }
    const detail: Result<string> = await this.context.client.get(WeiboSession.DESKTOP_ORIGIN +
      '/ajax/profile/detail?uid=' + encodeURIComponent(userId));
    if (detail.success && detail.data) {
      try {
        WeiboParser.mergeUserDetail(user, detail.data);
      } catch (error) {
        this.context.logResponseDrift('profile.detail', detail.data, 'PARSE_FAILED');
      }
    }
    return Result.ok<WeiboUser>(user);
  }

  async socialUsers(userId: string, followers: boolean, page: number): Promise<Result<PageResult<WeiboUser>>> {
    const url: string = WeiboSession.DESKTOP_ORIGIN +
      WeiboRequestPolicy.socialUsersPath(userId, followers, page);
    const response: Result<string> = await this.context.client.get(url);
    if (!response.success || !response.data) {
      return Result.fail<PageResult<WeiboUser>>(response.message, response.authRequired,
        response.failureKind, response.statusCode, '', response.retryAfterMs);
    }
    try {
      return Result.ok<PageResult<WeiboUser>>(WeiboParser.parseUsers(response.data, page));
    } catch (error) {
      return this.context.parseFailure<PageResult<WeiboUser>>('social.users', response.data);
    }
  }

  async follow(userId: string, following: boolean): Promise<Result<boolean>> {
    const operation: WeiboWriteOperation = new WeiboWriteOperation(accountManager.activeUserId, 'follow', userId, following.toString());
    return this.context.write<boolean>(operation,
      (): Promise<Result<boolean>> => this.followCurrent(userId, following));
  }

  private async followCurrent(userId: string, following: boolean): Promise<Result<boolean>> {
    const path: string = following ? '/ajax/friendships/destory' : '/ajax/friendships/create';
    const key: string = following ? 'uid=' : 'friend_uid=';
    return this.context.mutateAt(WeiboSession.DESKTOP_ORIGIN, path, key + encodeURIComponent(userId));
  }
}
