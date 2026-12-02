import { ApiFailureKind, Result } from '../model/WeiboModels';

export class WeiboWriteOperation {
  readonly accountId: string;
  readonly kind: string;
  readonly target: string;
  readonly content: string;
  readonly key: string;
  readonly scope: string;

  constructor(accountId: string, kind: string, target: string, content: string) {
    this.accountId = accountId;
    this.kind = kind;
    this.target = target;
    this.content = content;
    this.key = JSON.stringify([accountId, kind, target, content]);
    this.scope = JSON.stringify([accountId, kind, target]);
  }
}

export class WriteVerificationSnapshot {
  verification: number = 0;
  readonly summary: string;
  following: boolean | undefined = undefined;
  followersCount: number | undefined = undefined;
  likesCount: number | undefined = undefined;
  repostsCount: number | undefined = undefined;
  liked: boolean | undefined = undefined;
  favorited: boolean | undefined = undefined;

  constructor(summary: string) { this.summary = summary; }
}

class ActiveWriteAttempt {
  readonly accountId: string;
  discarded: boolean = false;
  constructor(accountId: string) { this.accountId = accountId; }
}

/** 未确认的副作用跨页面保留；读取最新记录后由用户明确结束核实或确认未发送，不自动重试。 */
export class WriteOperationGuard {
  private activeAttempts: Set<ActiveWriteAttempt> = new Set<ActiveWriteAttempt>();
  private completed: Map<string, Object> = new Map<string, Object>();
  private pending: Set<string> = new Set<string>();
  private uncertain: Map<string, WeiboWriteOperation> = new Map<string, WeiboWriteOperation>();
  private verified: Map<string, number> = new Map<string, number>();
  private verificationSequence: number = 0;
  private uncertaintySequence: number = 0;
  private attempts: Map<string, number> = new Map<string, number>();

  static isUncertain<T>(result: Result<T>): boolean {
    return !result.success && (result.failureKind === ApiFailureKind.RESULT_UNKNOWN ||
      result.failureKind === ApiFailureKind.NETWORK || result.failureKind === ApiFailureKind.PARSE ||
      result.statusCode === 408 || result.statusCode >= 500);
  }

  /** 账号被明确移除/退出后释放其迟到成功回执；普通切换保留以便回到原账号对账。 */
  removeCompletedAccount(accountId: string): void {
    this.activeAttempts.forEach((attempt: ActiveWriteAttempt): void => {
      if (attempt.accountId === accountId) { attempt.discarded = true; }
    });
    const prefix: string = JSON.stringify([accountId]).slice(0, -1) + ',';
    Array.from(this.completed.keys()).forEach((key: string): void => {
      if (key.startsWith(prefix)) { this.completed.delete(key); }
    });
  }

  operation(key: string): WeiboWriteOperation | undefined {
    return this.uncertain.get(key);
  }

  async run<T>(operation: WeiboWriteOperation, action: () => Promise<Result<T>>,
    current: () => boolean = (): boolean => true): Promise<Result<T>> {
    const key: string = operation.key;
    const completed: Object | undefined = this.completed.get(key);
    if (completed !== undefined) {
      // 同一操作 key 固定对应同一 Repository 返回类型；只重放已确认回执，不再发请求。
      if (!current()) { return Result.fail<T>('', true, ApiFailureKind.AUTH_EXPIRED); }
      this.completed.delete(key);
      return completed as Result<T>;
    }
    const unresolved: WeiboWriteOperation | undefined = Array.from(this.uncertain.values()).find(
      (item: WeiboWriteOperation): boolean => item.scope === operation.scope);
    if (unresolved !== undefined) {
      return Result.fail<T>('', false, ApiFailureKind.RESULT_UNKNOWN, 0, unresolved.key);
    }
    if (this.pending.has(operation.scope)) {
      return Result.fail<T>('');
    }
    const active: ActiveWriteAttempt = new ActiveWriteAttempt(operation.accountId);
    this.activeAttempts.add(active);
    this.pending.add(operation.scope);
    try {
      let result: Result<T>;
      try {
        result = await action();
      } catch (error) {
        result = Result.fail<T>('', false, ApiFailureKind.NETWORK);
      }
      if (WriteOperationGuard.isUncertain(result)) {
        this.uncertain.set(key, operation);
        this.attempts.set(key, ++this.uncertaintySequence);
        this.verified.delete(key);
        return current() && !active.discarded ? Result.fail<T>('', false, ApiFailureKind.RESULT_UNKNOWN, result.statusCode, key) :
          Result.fail<T>('', true, ApiFailureKind.AUTH_EXPIRED);
      }
      if (!current() || active.discarded) {
        if (result.success && !active.discarded) { this.completed.set(key, result); }
        return Result.fail<T>('', true, ApiFailureKind.AUTH_EXPIRED);
      }
      return result;
    } finally {
      this.pending.delete(operation.scope);
      this.activeAttempts.delete(active);
    }
  }

  attempt(key: string): number { return this.attempts.get(key) ?? 0; }

  markVerified(key: string, attempt: number): number {
    if (attempt === 0 || this.attempt(key) !== attempt) { return 0; }
    const ticket: number = ++this.verificationSequence;
    this.verified.set(key, ticket);
    return ticket;
  }

  confirmHandled(key: string, ticket: number): boolean {
    return this.closeVerified(key, ticket);
  }

  confirmNotSent(key: string, ticket: number): boolean {
    return this.closeVerified(key, ticket);
  }

  private closeVerified(key: string, ticket: number): boolean {
    if (ticket === 0 || this.verified.get(key) !== ticket) {
      return false;
    }
    this.uncertain.delete(key);
    this.attempts.delete(key);
    this.verified.delete(key);
    return true;
  }

}

export const writeOperationGuard: WriteOperationGuard = new WriteOperationGuard();
