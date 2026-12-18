import { ComposeAssistItem } from '../model/ComposeAssistModels';
import { SocialTextEntity } from '../model/WeiboModels';

const SOCIAL_TEXT_CACHE_LIMIT: number = 256;

export class SocialRichTextPart {
  readonly key: string;
  readonly text: string;
  readonly entity?: SocialTextEntity;
  readonly imageUrl: string;

  constructor(key: string, text: string, entity?: SocialTextEntity, imageUrl: string = '') {
    // ForEach 相同键不会重建 Span；虚拟行复用时必须同时识别正文与点击目标。
    this.key = JSON.stringify([key, text, entity?.kind.toString() ?? '',
      entity?.query ?? '', entity?.userId ?? '', entity?.url ?? '', entity?.isSuperTopic ?? false, imageUrl]);
    this.text = text;
    this.entity = entity;
    this.imageUrl = imageUrl;
  }
}

/** 缓存已解析实体的展示分段，避免卡片重建时重复创建子串和数组。 */
export class SocialRichTextCache {
  private cache: Map<string, SocialRichTextPart[]> = new Map<string, SocialRichTextPart[]>();
  private order: string[] = [];
  private emotions: Map<string, string> = new Map<string, string>();

  parts(text: string, entities: SocialTextEntity[]): SocialRichTextPart[] {
    const key: string = this.cacheKey(text, entities);
    const cached: SocialRichTextPart[] | undefined = this.cache.get(key);
    if (cached !== undefined) {
      return cached;
    }
    const parts: SocialRichTextPart[] = this.createParts(text, entities);
    this.cache.set(key, parts);
    this.order.push(key);
    if (this.order.length > SOCIAL_TEXT_CACHE_LIMIT) {
      const oldest: string | undefined = this.order.shift();
      if (oldest !== undefined) {
        this.cache.delete(oldest);
      }
    }
    return parts;
  }

  layoutLength(parts: SocialRichTextPart[], failedImages: string[]): number {
    let length = 0;
    for (const part of parts) {
      length += this.isImage(part, failedImages) ? 1 : part.text.length;
      if (part.entity?.isSuperTopic) { length++; }
    }
    return length;
  }

  private isImage(part: SocialRichTextPart, failedImages: string[]): boolean {
    return part.imageUrl.length > 0 && !failedImages.includes(part.imageUrl);
  }

  plainSelection(text: string, start: number, end: number, failedImages: string[]): string {
    const first: number = Math.min(start, end);
    const last: number = Math.max(start, end);
    const parts: SocialRichTextPart[] = this.parts(text, []);
    let cursor: number = 0;
    let selected: string = '';
    for (const part of parts) {
      const isImage: boolean = this.isImage(part, failedImages);
      // Text selection counts each ImageSpan as one UTF-16 position.
      const next: number = cursor + (isImage ? 1 : part.text.length);
      const from: number = Math.max(first, cursor);
      const to: number = Math.min(last, next);
      if (from < to) {
        selected += isImage ? part.text : part.text.substring(from - cursor, to - cursor);
      }
      if (next >= last) { break; }
      cursor = next;
    }
    return selected;
  }

  setEmotions(items: ComposeAssistItem[]): void {
    this.emotions.clear();
    items.forEach((item: ComposeAssistItem): void => { this.emotions.set(item.insertion, item.imageUrl); });
    this.clear();
  }

  private appendPlain(parts: SocialRichTextPart[], text: string, offset: number): void {
    const pattern: RegExp = /\[[^\[\]<>\r\n]+\]/g;
    let cursor: number = 0;
    let match: RegExpExecArray | null = pattern.exec(text);
    while (match !== null) {
      const image: string = this.emotions.get(match[0]) ?? '';
      if (image.length > 0) {
        if (match.index > cursor) {
          parts.push(new SocialRichTextPart('plain-' + (offset + cursor).toString(), text.substring(cursor, match.index)));
        }
        parts.push(new SocialRichTextPart('emotion-' + (offset + match.index).toString(), match[0], undefined, image));
        cursor = match.index + match[0].length;
      }
      match = pattern.exec(text);
    }
    if (cursor < text.length) {
      parts.push(new SocialRichTextPart('plain-' + (offset + cursor).toString(), text.substring(cursor)));
    }
  }

  clear(): void {
    this.cache.clear();
    this.order = [];
  }

  private cacheKey(text: string, entities: SocialTextEntity[]): string {
    let key: string = JSON.stringify(text);
    for (let index: number = 0; index < entities.length; index += 1) {
      const entity: SocialTextEntity = entities[index];
      key += '|' + entity.kind.toString() + ':' + entity.start.toString() + ':' + entity.length.toString() +
        ':' + entity.displayText + ':' + entity.query + ':' + entity.userId + ':' + entity.url +
        ':' + entity.isSuperTopic.toString();
    }
    return key;
  }

  private createParts(text: string, entities: SocialTextEntity[]): SocialRichTextPart[] {
    const parts: SocialRichTextPart[] = [];
    let cursor: number = 0;
    for (let index: number = 0; index < entities.length; index += 1) {
      const entity: SocialTextEntity = entities[index];
      const end: number = entity.start + entity.length;
      if (entity.start < cursor || entity.length <= 0 || end > text.length) {
        continue;
      }
      if (entity.start > cursor) {
        this.appendPlain(parts, text.substring(cursor, entity.start), cursor);
      }
      parts.push(new SocialRichTextPart('entity-' + entity.start.toString() + '-' + end.toString(),
        entity.isSuperTopic ? entity.query : text.substring(entity.start, end), entity));
      cursor = end;
    }
    if (cursor < text.length) {
      this.appendPlain(parts, text.substring(cursor), cursor);
    }
    return parts;
  }
}

export const socialRichTextCache: SocialRichTextCache = new SocialRichTextCache();
