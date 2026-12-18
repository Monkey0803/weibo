import { ComposeAssistItem, ComposeAssistPage } from '../model/ComposeAssistModels';
import { WeiboJson } from './WeiboJson';
import { MediaUrlPolicy } from './MediaUrlPolicy';

interface ComposeTopicCard { card_type?: number; title_sub?: string; desc?: string; card_group?: ComposeTopicCard[]; }
interface ComposeTopicResponse { ok?: number; data?: ComposeTopicData; }
interface ComposeTopicData { cards?: ComposeTopicCard[]; }
interface ComposeEmotionEntry { source?: string; group?: string; }

export class ComposeAssistParser {
  static topics(content: string): ComposeAssistPage {
    const response: ComposeTopicResponse = WeiboJson.parse<ComposeTopicResponse>(content);
    if (response.ok !== 1 || !Array.isArray(response.data?.cards)) { throw new Error('Invalid topic response'); }
    const items: ComposeAssistItem[] = [];
    ComposeAssistParser.topicCards(response.data?.cards ?? [], items, 0);
    if (items.length === 0 && (response.data?.cards?.length ?? 0) > 0) { throw new Error('Unrecognized topic cards'); }
    return new ComposeAssistPage(items, items.length > 0);
  }
  private static topicCards(cards: ComposeTopicCard[], items: ComposeAssistItem[], depth: number): void {
    if (depth > 8) { return; }
    cards.forEach((card: ComposeTopicCard): void => {
      if (card === null || typeof card !== 'object') { return; }
      if (Array.isArray(card.card_group)) { ComposeAssistParser.topicCards(card.card_group ?? [], items, depth + 1); }
      const label: string = typeof card.title_sub === 'string' ? card.title_sub : (typeof card.desc === 'string' ? card.desc : '');
      // Only explicit hashtag labels represent topics; never insert arbitrary search-card markup.
      const match: RegExpExecArray | null = /^#([^#<>\r\n]+)#$/.exec(label.trim());
      if (match !== null && !items.some((item: ComposeAssistItem): boolean => item.id === match[1])) {
        items.push(new ComposeAssistItem(match[1], '#' + match[1] + '#', '#' + match[1] + '#'));
      }
    });
  }
  static emotions(content: string): ComposeAssistPage {
    const directory: Record<string, ComposeEmotionEntry> = WeiboJson.parse<Record<string, ComposeEmotionEntry>>(content);
    if (directory === null || typeof directory !== 'object' || Array.isArray(directory)) { throw new Error('Invalid emotion response'); }
    const items: ComposeAssistItem[] = [];
    Object.getOwnPropertyNames(directory).forEach((phrase: string): void => {
      const entry: ComposeEmotionEntry = directory[phrase];
      if (entry === null || typeof entry !== 'object' || typeof entry.group !== 'string') { return; }
      const image: string = ComposeAssistParser.emotionImage(typeof entry.source === 'string' ? entry.source : '');
      if (/^[^\[\]<>\r\n]+$/.test(phrase) && image.length > 0) {
        const marker: string = '[' + phrase + ']';
        items.push(new ComposeAssistItem(marker, marker, marker, image, entry.group === 'default' ? '' : entry.group,
          entry.group !== '_'));
      }
    });
    if (items.length === 0) { throw new Error('Empty emotion directory'); }
    return new ComposeAssistPage(items);
  }
  static emotionImage(source: string): string {
    const safe: string = MediaUrlPolicy.https(source);
    return /^https:\/\/(?:[a-z0-9-]+\.)*(?:sinaimg\.cn|sinajs\.cn)\//i.test(safe) ? safe : '';
  }
}
