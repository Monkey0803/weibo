import { FailurePresentation } from '../service/FailurePresentation';
import { UserContentLimits } from '../common/constants/UserContentLimits';
import { WeiboSession } from '../service/WeiboSession';
import { ListMerge } from '../service/ListMerge';
import { DirectMessage, DirectMessagePage } from '../model/DirectMessageModels';
import { ApiFailureKind, LoadState, Result } from '../model/WeiboModels';
import { weiboRepository } from '../service/WeiboRepository';

export interface DirectMessageThreadRepository {
  directMessages(userId: string, currentUserId: string, cursor?: string): Promise<Result<DirectMessagePage>>;
  sendDirectMessage(userId: string, currentUserId: string, text: string): Promise<Result<DirectMessage>>;
}

@ObservedV2
export class DirectMessageThreadViewModel {
  @Trace items: DirectMessage[] = [];
  @Trace state: LoadState = LoadState.IDLE;
  @Trace loadingOlder: boolean = false;
  @Trace hasOlder: boolean = false;
  @Trace sending: boolean = false;
  @Trace refreshingLatest: boolean = false;
  @Trace latestGap: boolean = false;
  @Trace latestError: string = '';
  @Trace latestFailureKind: ApiFailureKind = ApiFailureKind.NONE;
  private latestSequence: number = 0;
  private sessionGeneration: number = WeiboSession.generation();
  @Trace draft: string = '';
  @Trace errorMessage: string = '';
  @Trace olderFailed: boolean = false;
  @Trace olderKind: ApiFailureKind = ApiFailureKind.NONE;
  @Trace failureKind: ApiFailureKind = ApiFailureKind.NONE;
  private peerId: string = '';
  private accountId: string = '';
  private cursor: string = '';
  private requestSequence: number = 0;

  private readonly repository: DirectMessageThreadRepository;

  constructor(repository: DirectMessageThreadRepository = weiboRepository) {
    this.repository = repository;
  }

  firstUnread(count: number): number {
    if (!Number.isFinite(count) || count <= 0) { return -1; }
    let remaining = Math.floor(count);
    let oldest = -1;
    for (let index = this.items.length - 1; index >= 0; index--) {
      if (!this.items[index].outgoing) {
        oldest = index;
        if (--remaining === 0) { break; }
      }
    }
    return oldest;
  }

  async load(peerId: string, accountId: string): Promise<void> {
    if (this.sending) {
      return;
    }
    const sequence: number = ++this.requestSequence;
    this.cancelLatest(); this.latestGap = false; this.latestError = ''; this.latestFailureKind = ApiFailureKind.NONE;
    this.sessionGeneration = WeiboSession.generation();
    this.peerId = peerId;
    this.accountId = accountId;
    this.items = [];
    this.cursor = '';
    this.olderFailed = false;
    this.hasOlder = false;
    this.loadingOlder = false;
    this.state = LoadState.LOADING;
    this.errorMessage = '';
    this.failureKind = ApiFailureKind.NONE;
    const result: Result<DirectMessagePage> = await this.repository.directMessages(peerId, accountId);
    if (sequence !== this.requestSequence || peerId !== this.peerId || accountId !== this.accountId || this.sessionGeneration !== WeiboSession.generation()) {
      return;
    }
    if (result.success && result.data) {
      this.items = result.data.items;
      this.cursor = result.data.nextCursor;
      this.hasOlder = result.data.hasMore;
      this.state = this.items.length > 0 ? LoadState.READY : LoadState.EMPTY;
    } else {
      this.errorMessage = result.message;
      this.failureKind = FailurePresentation.kind(result);
      this.state = LoadState.ERROR;
    }
  }

  cancelLatest(): void { this.latestSequence++; this.refreshingLatest = false; }

  clear(): void {
    this.invalidate(); this.items = []; this.draft = ''; this.peerId = ''; this.accountId = '';
    this.olderFailed = false;
    this.hasOlder = false; this.state = LoadState.IDLE; this.latestError = ''; this.latestGap = false;
  }

  async refreshLatest(): Promise<boolean> {
    if (this.refreshingLatest || this.sending || this.state === LoadState.LOADING ||
      this.peerId.length === 0 || this.sessionGeneration !== WeiboSession.generation()) { return false; }
    const sequence: number = this.requestSequence;
    const latest: number = ++this.latestSequence;
    const peer: string = this.peerId;
    const account: string = this.accountId;
    this.refreshingLatest = true; this.latestError = ''; this.latestFailureKind = ApiFailureKind.NONE;
    this.latestGap = false;
    let cursor: string = '';
    let incoming: DirectMessage[] = [];
    let oldestCursor: string = '';
    let more: boolean = false;
    let connected: boolean = false;
    for (let page: number = 0; page < UserContentLimits.MESSAGE_BACKFILL_MAX_PAGES; page++) {
      const result: Result<DirectMessagePage> = await this.repository.directMessages(peer, account, cursor);
      if (sequence !== this.requestSequence || latest !== this.latestSequence ||
        peer !== this.peerId || account !== this.accountId || this.sessionGeneration !== WeiboSession.generation()) { return false; }
      if (!result.success || !result.data) {
        this.refreshingLatest = false; this.latestError = result.message; this.latestFailureKind = FailurePresentation.kind(result); return false;
      }
      incoming = this.mergeOlder(result.data.items, incoming);
      oldestCursor = result.data.nextCursor; more = result.data.hasMore;
      connected = this.items.length === 0 || !more || result.data.items.some((item: DirectMessage): boolean =>
        this.items.some((existing: DirectMessage): boolean => existing.id === item.id));
      if (connected) { break; }
      if (oldestCursor.length === 0 || oldestCursor === cursor) { break; }
      cursor = oldestCursor;
    }
    this.refreshingLatest = false;
    if (!connected) { this.latestGap = true; return false; }
    if (this.items.length === 0) { this.cursor = oldestCursor; this.hasOlder = more; }
    this.items = this.mergeOlder(this.items, incoming);
    // Production IDs are monotonic decimal strings; never convert them to Number.
    if (this.items.every((item: DirectMessage): boolean => /^[0-9]+$/.test(item.id))) {
      this.items = this.items.slice().sort((left: DirectMessage, right: DirectMessage): number =>
        left.id.length !== right.id.length ? left.id.length - right.id.length : (left.id < right.id ? -1 : left.id > right.id ? 1 : 0));
    }
    this.state = this.items.length > 0 ? LoadState.READY : LoadState.EMPTY;
    return true;
  }

  async loadOlder(): Promise<void> {
    if (this.loadingOlder || !this.hasOlder || this.peerId.length === 0) {
      return;
    }
    const sequence: number = this.requestSequence;
    const peerId: string = this.peerId;
    const accountId: string = this.accountId;
    const cursor: string = this.cursor;
    this.olderFailed = false;
    this.loadingOlder = true;
    const result: Result<DirectMessagePage> = await this.repository.directMessages(peerId, accountId, cursor);
    if (sequence !== this.requestSequence || peerId !== this.peerId || accountId !== this.accountId || this.sessionGeneration !== WeiboSession.generation()) {
      return;
    }
    if (result.success && result.data) {
      this.items = this.mergeOlder(result.data.items, this.items);
      this.cursor = result.data.nextCursor;
      this.hasOlder = result.data.hasMore;
      this.errorMessage = '';
    } else {
      this.errorMessage = result.message;
      this.olderFailed = true;
      this.olderKind = FailurePresentation.kind(result);
    }
    this.loadingOlder = false;
  }

  canSend(): boolean {
    return this.sessionGeneration === WeiboSession.generation() &&
      !FailurePresentation.loginKind(this.failureKind) && !FailurePresentation.loginKind(this.latestFailureKind) &&
      !(this.olderFailed && FailurePresentation.loginKind(this.olderKind)) &&
      !this.sending && this.draft.trim().length > 0 &&
      this.peerId.length > 0 && this.accountId.length > 0;
  }

  async send(): Promise<Result<DirectMessage>> {
    const content: string = this.draft.trim();
    if (!this.canSend()) {
      return Result.fail<DirectMessage>('');
    }
    const sequence: number = this.requestSequence;
    const peerId: string = this.peerId;
    const accountId: string = this.accountId;
    this.sending = true;
    this.errorMessage = '';
    this.failureKind = ApiFailureKind.NONE;
    const result: Result<DirectMessage> =
      await this.repository.sendDirectMessage(peerId, accountId, content);
    if (sequence !== this.requestSequence || peerId !== this.peerId || accountId !== this.accountId || this.sessionGeneration !== WeiboSession.generation()) {
      return Result.fail<DirectMessage>('');
    }
    this.sending = false;
    if (result.success && result.data) {
      this.items = this.mergeOlder(this.items, [result.data]);
      this.state = LoadState.READY;
      this.draft = '';
    } else {
      this.errorMessage = result.message;
      this.failureKind = FailurePresentation.kind(result);
    }
    return result;
  }

  invalidate(): void {
    this.requestSequence++;
    this.cancelLatest();
    this.sending = false;
    this.loadingOlder = false;
  }

  private mergeOlder(first: DirectMessage[], second: DirectMessage[]): DirectMessage[] {
    return ListMerge.concatUnique<DirectMessage>(first, second,
      (item: DirectMessage): string => item.id);
  }
}
