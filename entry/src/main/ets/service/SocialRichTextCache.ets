import { SocialTextEntity } from '../model/WeiboModels';

const SOCIAL_TEXT_CACHE_LIMIT: number = 256;

export class SocialRichTextPart {
  readonly key: string;
  readonly text: string;
  readonly entity?: SocialTextEntity;

  constructor(key: string, text: string, entity?: SocialTextEntity) {
    // ForEach 相同键不会重建 Span；虚拟行复用时必须同时识别正文与点击目标。
    this.key = JSON.stringify([key, text, entity?.kind.toString() ?? '',
      entity?.query ?? '', entity?.userId ?? '', entity?.url ?? '', entity?.isSuperTopic ?? false]);
    this.text = text;
    this.entity = entity;
  }
}

/** 缓存已解析实体的展示分段，避免卡片重建时重复创建子串和数组。 */
export class SocialRichTextCache {
  private cache: Map<string, SocialRichTextPart[]> = new Map<string, SocialRichTextPart[]>();
  private order: string[] = [];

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

  clear(): void {
    this.cache.clear();
    this.order = [];
  }

  private cacheKey(text: string, entities: SocialTextEntity[]): string {
    let key: string = text;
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
        parts.push(new SocialRichTextPart('plain-' + cursor.toString() + '-' + entity.start.toString(),
          text.substring(cursor, entity.start)));
      }
      parts.push(new SocialRichTextPart('entity-' + entity.start.toString() + '-' + end.toString(),
        entity.isSuperTopic ? entity.query : text.substring(entity.start, end), entity));
      cursor = end;
    }
    if (cursor < text.length) {
      parts.push(new SocialRichTextPart('plain-' + cursor.toString() + '-' + text.length.toString(),
        text.substring(cursor)));
    }
    return parts;
  }
}

export const socialRichTextCache: SocialRichTextCache = new SocialRichTextCache();
