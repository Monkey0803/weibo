import { accountManager } from './AccountManager';
import { WeiboWriteOperation } from './WriteOperationGuard';
import { ApiFailureKind, Result } from '../model/WeiboModels';
import { DirectMessage, DirectMessageConversationPage, DirectMessagePage } from '../model/DirectMessageModels';
import { DirectMessageRequestPolicy } from './DirectMessageRequestPolicy';
import { WeiboDirectMessageParser } from './WeiboDirectMessageParser';
import { WeiboRepositoryContext } from './WeiboRepositoryContext';

export class WeiboDirectMessageRepository {
  private readonly context: WeiboRepositoryContext;

  constructor(context: WeiboRepositoryContext) { this.context = context; }

  async directMessageConversations(cursor: string = ''): Promise<Result<DirectMessageConversationPage>> {
    const response: Result<string> = await this.context.client.get(
      DirectMessageRequestPolicy.API_ORIGIN + DirectMessageRequestPolicy.contactsPath(cursor),
      DirectMessageRequestPolicy.REFERER);
    if (!response.success || !response.data) {
      return Result.fail<DirectMessageConversationPage>(response.message, response.authRequired,
        response.failureKind, response.statusCode, '', response.retryAfterMs);
    }
    this.context.logResponseShape('direct_messages.contacts', response.data);
    try {
      return Result.ok<DirectMessageConversationPage>(
        WeiboDirectMessageParser.parseConversations(response.data));
    } catch (error) {
      return this.context.parseFailure<DirectMessageConversationPage>('direct_messages.contacts', response.data);
    }
  }

  async directMessages(userId: string, currentUserId: string,
    maxId: string = ''): Promise<Result<DirectMessagePage>> {
    const response: Result<string> = await this.context.client.get(
      DirectMessageRequestPolicy.API_ORIGIN + DirectMessageRequestPolicy.conversationPath(userId, maxId),
      DirectMessageRequestPolicy.REFERER);
    if (!response.success || !response.data) {
      return Result.fail<DirectMessagePage>(response.message, response.authRequired,
        response.failureKind, response.statusCode, '', response.retryAfterMs);
    }
    this.context.logResponseShape('direct_messages.conversation', response.data);
    try {
      return Result.ok<DirectMessagePage>(WeiboDirectMessageParser.parseMessages(response.data, currentUserId));
    } catch (error) {
      return this.context.parseFailure<DirectMessagePage>('direct_messages.conversation', response.data);
    }
  }

  async sendDirectMessage(userId: string, currentUserId: string,
    text: string): Promise<Result<DirectMessage>> {
    const operation: WeiboWriteOperation = new WeiboWriteOperation(accountManager.activeUserId, 'message', userId, text);
    return this.context.write<DirectMessage>(operation,
      (): Promise<Result<DirectMessage>> => this.sendDirectMessageCurrent(userId, currentUserId, text));
  }

  private async sendDirectMessageCurrent(userId: string, currentUserId: string,
    text: string): Promise<Result<DirectMessage>> {
    const response: Result<string> = await this.context.client.post(
      DirectMessageRequestPolicy.API_ORIGIN + DirectMessageRequestPolicy.sendPath(),
      DirectMessageRequestPolicy.sendBody(userId, text), DirectMessageRequestPolicy.REFERER);
    if (!response.success || !response.data) {
      return Result.fail<DirectMessage>(response.message, response.authRequired,
        response.success ? ApiFailureKind.PARSE : response.failureKind, response.statusCode, '', response.retryAfterMs);
    }
    try {
      return Result.ok<DirectMessage>(WeiboDirectMessageParser.parseSent(response.data, currentUserId));
    } catch (error) {
      return this.context.parseFailure<DirectMessage>('direct_messages.send', response.data);
    }
  }
}
