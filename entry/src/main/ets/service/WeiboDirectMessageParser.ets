import { WeiboJson } from './WeiboJson';
import { MediaUrlPolicy } from './MediaUrlPolicy';
import {
  DirectMessage,
  DirectMessageConversation,
  DirectMessageConversationPage,
  DirectMessagePage
} from '../model/DirectMessageModels';
import { WeiboUser } from '../model/WeiboModels';
import { SocialTextParser } from './SocialTextParser';
import { DirectMessageRequestPolicy } from './DirectMessageRequestPolicy';

interface DirectMessageApiUser {
  id?: number | string;
  idstr?: string;
  name?: string;
  screen_name?: string;
  profile_image_url?: string;
  avatar_large?: string;
  avatar_hd?: string;
}

interface DirectMessageApiItem {
  id?: number | string;
  idstr?: string;
  mid?: number | string;
  text?: string;
  text_raw?: string;
  created_at?: string;
  sender_id?: number | string;
  sender_idstr?: string;
  recipient_id?: number | string;
  recipient_idstr?: string;
  sender?: DirectMessageApiUser;
  recipient?: DirectMessageApiUser;
}

interface DirectMessageApiContact {
  user?: DirectMessageApiUser;
  message?: DirectMessageApiItem;
  last_direct_message?: DirectMessageApiItem;
  last_message?: DirectMessageApiItem;
  direct_message?: DirectMessageApiItem;
  unread_count?: number;
  unread?: number;
}

interface DirectMessageApiData {
  contacts?: DirectMessageApiContact[];
  direct_messages?: DirectMessageApiItem[];
  direct_message?: DirectMessageApiItem;
  next_cursor?: number | string;
  cursor?: number | string;
}

interface DirectMessageApiEnvelope extends DirectMessageApiItem {
  contacts?: DirectMessageApiContact[];
  direct_messages?: DirectMessageApiItem[];
  direct_message?: DirectMessageApiItem;
  data?: DirectMessageApiData | DirectMessageApiItem;
  next_cursor?: number | string;
  cursor?: number | string;
}

export class WeiboDirectMessageParser {
  static parseConversations(content: string): DirectMessageConversationPage {
    const root: DirectMessageApiEnvelope = WeiboJson.parse<DirectMessageApiEnvelope>(content);
    const contacts: DirectMessageApiContact[] | undefined = root.contacts ??
      WeiboDirectMessageParser.dataObject(root)?.contacts;
    if (contacts === undefined) {
      throw new Error('direct message contacts shape changed');
    }
    const items: DirectMessageConversation[] = [];
    const userIds: Set<string> = new Set<string>();
    contacts.forEach((source: DirectMessageApiContact): void => {
      const conversation: DirectMessageConversation = WeiboDirectMessageParser.conversation(source);
      if (conversation.user.id.length > 0 && !userIds.has(conversation.user.id)) {
        userIds.add(conversation.user.id);
        items.push(conversation);
      }
    });
    if (contacts.length > 0 && items.length === 0) { throw new Error('direct message contacts identities missing'); }
    const cursor: string = WeiboDirectMessageParser.cursor(root);
    return new DirectMessageConversationPage(items, cursor, cursor.length > 0);
  }

  static parseMessages(content: string, currentUserId: string,
    pageSize: number = DirectMessageRequestPolicy.PAGE_SIZE): DirectMessagePage {
    const root: DirectMessageApiEnvelope = WeiboJson.parse<DirectMessageApiEnvelope>(content);
    const sources: DirectMessageApiItem[] | undefined = root.direct_messages ??
      WeiboDirectMessageParser.dataObject(root)?.direct_messages;
    if (sources === undefined) {
      throw new Error('direct message conversation shape changed');
    }
    const items: DirectMessage[] = [];
    const ids: Set<string> = new Set<string>();
    sources.forEach((source: DirectMessageApiItem): void => {
      const item: DirectMessage = WeiboDirectMessageParser.message(source, currentUserId);
      if (item.id.length > 0 && !ids.has(item.id)) {
        ids.add(item.id);
        items.push(item);
      }
    });
    if (sources.length > 0 && items.length === 0) { throw new Error('direct message identities missing'); }
    items.reverse();
    const explicitCursor: string = WeiboDirectMessageParser.cursor(root);
    const oldestId: string = items.length > 0 ? items[0].id : '';
    const derivedCursor: string = sources.length >= pageSize ? DirectMessageRequestPolicy.previousId(oldestId) : '';
    const cursor: string = explicitCursor.length > 0 ? explicitCursor : derivedCursor;
    return new DirectMessagePage(items, cursor, cursor.length > 0);
  }

  static parseSent(content: string, currentUserId: string): DirectMessage {
    const root: DirectMessageApiEnvelope = WeiboJson.parse<DirectMessageApiEnvelope>(content);
    const data: DirectMessageApiData | undefined = WeiboDirectMessageParser.dataObject(root);
    const source: DirectMessageApiItem = root.direct_message ?? data?.direct_message ??
      WeiboDirectMessageParser.dataItem(root) ?? root;
    const item: DirectMessage = WeiboDirectMessageParser.message(source, currentUserId);
    if (item.id.length === 0 || item.text.length === 0) {
      throw new Error('direct message send shape changed');
    }
    item.outgoing = true;
    return item;
  }

  private static conversation(source: DirectMessageApiContact): DirectMessageConversation {
    const result: DirectMessageConversation = new DirectMessageConversation();
    result.user = WeiboDirectMessageParser.user(source.user);
    const last: DirectMessageApiItem | undefined = source.message ?? source.last_direct_message ??
      source.last_message ?? source.direct_message;
    if (last !== undefined) {
      result.lastMessage = WeiboDirectMessageParser.message(last, '');
      if (result.user.id.length === 0) {
        result.user = WeiboDirectMessageParser.peer(last);
      }
    }
    result.unreadCount = Math.max(0, Math.floor(source.unread_count ?? source.unread ?? 0));
    return result;
  }

  private static message(source: DirectMessageApiItem, currentUserId: string): DirectMessage {
    const result: DirectMessage = new DirectMessage();
    result.id = WeiboDirectMessageParser.scalar(source.idstr ?? source.mid ?? source.id);
    result.text = SocialTextParser.clean(source.text_raw ?? source.text ?? '');
    result.createdAt = source.created_at ?? '';
    result.senderId = WeiboDirectMessageParser.scalar(source.sender_idstr ?? source.sender_id ??
      source.sender?.idstr ?? source.sender?.id);
    result.recipientId = WeiboDirectMessageParser.scalar(source.recipient_idstr ?? source.recipient_id ??
      source.recipient?.idstr ?? source.recipient?.id);
    result.outgoing = currentUserId.length > 0 && result.senderId === currentUserId;
    return result;
  }

  private static peer(source: DirectMessageApiItem): WeiboUser {
    return WeiboDirectMessageParser.user(source.sender ?? source.recipient);
  }

  private static user(source: DirectMessageApiUser | undefined): WeiboUser {
    const result: WeiboUser = new WeiboUser();
    if (source === undefined) {
      return result;
    }
    result.id = WeiboDirectMessageParser.scalar(source.idstr ?? source.id);
    result.name = source.screen_name ?? source.name ?? '';
    result.avatarUrl = MediaUrlPolicy.https(source.avatar_hd ?? source.avatar_large ?? source.profile_image_url ?? '');
    return result;
  }

  private static dataObject(root: DirectMessageApiEnvelope): DirectMessageApiData | undefined {
    const data: DirectMessageApiData | DirectMessageApiItem | undefined = root.data;
    if (data === undefined) {
      return undefined;
    }
    const candidate: DirectMessageApiData = data as DirectMessageApiData;
    return candidate.contacts !== undefined || candidate.direct_messages !== undefined ||
      candidate.direct_message !== undefined || candidate.next_cursor !== undefined || candidate.cursor !== undefined ?
      candidate : undefined;
  }

  private static dataItem(root: DirectMessageApiEnvelope): DirectMessageApiItem | undefined {
    if (root.data === undefined || WeiboDirectMessageParser.dataObject(root) !== undefined) {
      return undefined;
    }
    return root.data as DirectMessageApiItem;
  }

  private static cursor(root: DirectMessageApiEnvelope): string {
    const data: DirectMessageApiData | undefined = WeiboDirectMessageParser.dataObject(root);
    const value: string = WeiboDirectMessageParser.scalar(data?.next_cursor ?? data?.cursor ??
      root.next_cursor ?? root.cursor);
    return value === '0' ? '' : value;
  }

  private static scalar(value: number | string | undefined): string {
    return WeiboJson.id(value);
  }
}
