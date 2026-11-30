import { WeiboUser } from './WeiboModels';

export enum NotificationKind {
  COMMENT = 0,
  LIKE = 1,
  MENTION = 2
}

export class WeiboNotification {
  id: string = '';
  kind: NotificationKind = NotificationKind.COMMENT;
  actor: WeiboUser = new WeiboUser();
  text: string = '';
  createdAt: string = '';
  targetPostId: string = '';
  targetPostText: string = '';
}

export class NotificationPageResult {
  readonly items: WeiboNotification[];
  readonly nextPage: number;
  readonly hasMore: boolean;
  readonly nextCursor: string;

  constructor(items: WeiboNotification[], nextPage: number, hasMore: boolean, nextCursor: string = '') {
    this.items = items;
    this.nextPage = nextPage;
    this.hasMore = hasMore;
    this.nextCursor = nextCursor;
  }
}

export class NotificationUnreadCounts {
  readonly comments: number;
  readonly likes: number;
  readonly mentions: number;

  constructor(comments: number = 0, likes: number = 0, mentions: number = 0) {
    this.comments = comments;
    this.likes = likes;
    this.mentions = mentions;
  }

  total(): number {
    return this.comments + this.likes + this.mentions;
  }
}
