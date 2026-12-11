export enum ComposeAssistKind { NONE, USERS, TOPICS, EMOTIONS }
export class ComposeAssistItem {
  readonly id: string;
  readonly title: string;
  readonly insertion: string;
  readonly imageUrl: string;
  readonly category: string;
  constructor(id: string, title: string, insertion: string, imageUrl: string = '', category: string = '') {
    this.id = id; this.title = title; this.insertion = insertion; this.imageUrl = imageUrl; this.category = category;
  }
}
export class ComposeAssistPage {
  readonly items: ComposeAssistItem[];
  readonly hasMore: boolean;
  constructor(items: ComposeAssistItem[] = [], hasMore: boolean = false) { this.items = items; this.hasMore = hasMore; }
}
