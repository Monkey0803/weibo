import { ComposeAssistItem, ComposeAssistPage } from '../model/ComposeAssistModels';
import { ApiFailureKind, Result } from '../model/WeiboModels';
import { ComposeAssistLimits } from '../common/constants/ComposeAssistLimits';
import { composeEmotionCache, ComposeEmotionRecord, ComposeEmotionStorage } from './ComposeEmotionCache';
import { SocialRichTextCache, socialRichTextCache } from './SocialRichTextCache';
import { weiboRepository } from './WeiboRepository';

export interface SocialEmotionRepository {
  composeEmotions(): Promise<Result<ComposeAssistPage>>;
}

/** Public, account-independent directory. One request shared by all visible rich texts. */
@ObservedV2
export class SocialEmotionCatalog {
  @Trace revision: number = 0;
  @Trace items: ComposeAssistItem[] = [];
  private restored: boolean = false;
  private updatedAt: number = 0;
  private nextRetry: number = 0;
  private pending?: Promise<Result<ComposeAssistPage>>;
  private failure: Result<ComposeAssistPage> = Result.fail<ComposeAssistPage>('', false, ApiFailureKind.NETWORK);
  private readonly repository: SocialEmotionRepository;
  private readonly cache: SocialRichTextCache;
  private readonly storage?: ComposeEmotionStorage;

  constructor(repository: SocialEmotionRepository = weiboRepository, cache: SocialRichTextCache = socialRichTextCache,
    storage?: ComposeEmotionStorage) {
    this.repository = repository;
    this.cache = cache;
    this.storage = storage;
  }

  restore(): void {
    if (this.restored || this.items.length > 0) { return; }
    this.restored = true;
    try {
      const record: ComposeEmotionRecord | undefined = this.storage?.read('');
      if (record !== undefined && record.items.length > 0) {
        this.update(record.items, record.updatedAt);
      }
    } catch (_) {}
  }

  needsRefresh(): boolean {
    return this.items.length === 0 || Date.now() - this.updatedAt >= ComposeAssistLimits.EMOTION_TTL_MS;
  }

  async ensureLoaded(): Promise<void> {
    await this.composeEmotions();
  }

  composeEmotions(): Promise<Result<ComposeAssistPage>> {
    this.restore();
    if (this.pending !== undefined) { return this.pending; }
    if (!this.needsRefresh()) {
      return Promise.resolve(Result.ok<ComposeAssistPage>(new ComposeAssistPage(this.items)));
    }
    if (Date.now() < this.nextRetry) { return Promise.resolve(this.failure); }
    this.pending = this.refresh().then((result: Result<ComposeAssistPage>): Result<ComposeAssistPage> => {
      this.pending = undefined;
      return result;
    });
    return this.pending;
  }

  private async refresh(): Promise<Result<ComposeAssistPage>> {
    let result: Result<ComposeAssistPage>;
    try {
      result = await this.repository.composeEmotions();
    } catch (_) {
      result = Result.fail<ComposeAssistPage>('', false, ApiFailureKind.NETWORK);
    }
    if (result.success && result.data !== undefined && result.data.items.length > 0) {
      this.update(result.data.items, Date.now());
      const record: ComposeEmotionRecord = new ComposeEmotionRecord();
      record.items = this.items;
      record.updatedAt = this.updatedAt;
      try { this.storage?.write(record); } catch (_) {}
      return result;
    }
    this.failure = result.success ? Result.fail<ComposeAssistPage>('', false, ApiFailureKind.PARSE) : result;
    this.nextRetry = Date.now() + ComposeAssistLimits.EMOTION_RETRY_MS;
    return this.failure;
  }

  private update(items: ComposeAssistItem[], updatedAt: number): void {
    this.cache.setEmotions(items);
    this.updatedAt = Math.min(updatedAt, Date.now());
    this.items = items;
    this.revision++;
  }
}

export const socialEmotionCatalog: SocialEmotionCatalog =
  new SocialEmotionCatalog(undefined, socialRichTextCache, composeEmotionCache);
