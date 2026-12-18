import { WeiboUser } from './WeiboModels';

export class DirectMessage {
  id: string = '';
  text: string = '';
  createdAt: string = '';
  senderId: string = '';
  recipientId: string = '';
  outgoing: boolean = false;
}

export class DirectMessageConversation {
  user: WeiboUser = new WeiboUser();
  lastMessage: DirectMessage = new DirectMessage();
  unreadCount: number = 0;
}

export class DirectMessageConversationPage {
  readonly items: DirectMessageConversation[];
  readonly nextCursor: string;
  readonly hasMore: boolean;

  constructor(items: DirectMessageConversation[], nextCursor: string = '', hasMore: boolean = false) {
    this.items = items;
    this.nextCursor = nextCursor;
    this.hasMore = hasMore;
  }
}

export class DirectMessagePage {
  readonly items: DirectMessage[];
  readonly nextCursor: string;
  readonly hasMore: boolean;

  constructor(items: DirectMessage[], nextCursor: string = '', hasMore: boolean = false) {
    this.items = items;
    this.nextCursor = nextCursor;
    this.hasMore = hasMore;
  }
}

export class DirectMessageRouteParam {
  readonly userId: string;
  readonly title: ResourceStr;
  readonly avatarUrl: string;

  readonly unreadCount: number;
  constructor(userId: string, title: ResourceStr, avatarUrl: string = '', unreadCount: number = 0) {
    this.unreadCount = unreadCount;
    this.userId = userId;
    this.title = title;
    this.avatarUrl = avatarUrl;
  }
}
