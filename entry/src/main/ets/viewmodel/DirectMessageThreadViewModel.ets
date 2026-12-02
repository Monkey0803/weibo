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
  @Trace draft: string = '';
  @Trace errorMessage: string = '';
  @Trace failureKind: ApiFailureKind = ApiFailureKind.NONE;
  private peerId: string = '';
  private accountId: string = '';
  private cursor: string = '';
  private requestSequence: number = 0;

  private readonly repository: DirectMessageThreadRepository;

  constructor(repository: DirectMessageThreadRepository = weiboRepository) {
    this.repository = repository;
  }

  async load(peerId: string, accountId: string): Promise<void> {
    if (this.sending) {
      return;
    }
    const sequence: number = ++this.requestSequence;
    this.peerId = peerId;
    this.accountId = accountId;
    this.items = [];
    this.cursor = '';
    this.hasOlder = false;
    this.loadingOlder = false;
    this.state = LoadState.LOADING;
    this.errorMessage = '';
    this.failureKind = ApiFailureKind.NONE;
    const result: Result<DirectMessagePage> = await this.repository.directMessages(peerId, accountId);
    if (sequence !== this.requestSequence || peerId !== this.peerId || accountId !== this.accountId) {
      return;
    }
    if (result.success && result.data) {
      this.items = result.data.items;
      this.cursor = result.data.nextCursor;
      this.hasOlder = result.data.hasMore;
      this.state = this.items.length > 0 ? LoadState.READY : LoadState.EMPTY;
    } else {
      this.errorMessage = result.message;
      this.failureKind = result.failureKind;
      this.state = LoadState.ERROR;
    }
  }

  async loadOlder(): Promise<void> {
    if (this.loadingOlder || !this.hasOlder || this.peerId.length === 0) {
      return;
    }
    const sequence: number = this.requestSequence;
    const peerId: string = this.peerId;
    const accountId: string = this.accountId;
    const cursor: string = this.cursor;
    this.loadingOlder = true;
    const result: Result<DirectMessagePage> = await this.repository.directMessages(peerId, accountId, cursor);
    if (sequence !== this.requestSequence || peerId !== this.peerId || accountId !== this.accountId) {
      return;
    }
    if (result.success && result.data) {
      this.items = this.mergeOlder(result.data.items, this.items);
      this.cursor = result.data.nextCursor;
      this.hasOlder = result.data.hasMore;
      this.errorMessage = '';
    } else {
      this.errorMessage = result.message;
      this.failureKind = result.failureKind;
    }
    this.loadingOlder = false;
  }

  canSend(): boolean {
    return !this.sending && this.draft.trim().length > 0 &&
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
    if (sequence !== this.requestSequence || peerId !== this.peerId || accountId !== this.accountId) {
      return Result.fail<DirectMessage>('');
    }
    this.sending = false;
    if (result.success && result.data) {
      this.items = this.mergeOlder(this.items, [result.data]);
      this.state = LoadState.READY;
      this.draft = '';
    } else {
      this.errorMessage = result.message;
      this.failureKind = result.failureKind;
    }
    return result;
  }

  invalidate(): void {
    this.requestSequence++;
    this.sending = false;
    this.loadingOlder = false;
  }

  private mergeOlder(first: DirectMessage[], second: DirectMessage[]): DirectMessage[] {
    const result: DirectMessage[] = [];
    const ids: Set<string> = new Set<string>();
    first.concat(second).forEach((item: DirectMessage): void => {
      if (!ids.has(item.id)) {
        ids.add(item.id);
        result.push(item);
      }
    });
    return result;
  }
}
