export enum ComposeAssistKind { NONE, USERS, TOPICS, EMOTIONS }
export class ComposeAssistItem {
  readonly id: string;
  readonly title: string;
  readonly insertion: string;
  readonly imageUrl: string;
  readonly category: string;
  readonly selectable: boolean;
  constructor(id: string, title: string, insertion: string, imageUrl: string = '', category: string = '',
    selectable: boolean = true) {
    this.id = id; this.title = title; this.insertion = insertion; this.imageUrl = imageUrl; this.category = category;
    this.selectable = selectable;
  }
}
export class ComposeAssistPage {
  readonly items: ComposeAssistItem[];
  readonly hasMore: boolean;
  constructor(items: ComposeAssistItem[] = [], hasMore: boolean = false) { this.items = items; this.hasMore = hasMore; }
}
