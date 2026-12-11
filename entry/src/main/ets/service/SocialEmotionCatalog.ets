import { ComposeAssistPage } from '../model/ComposeAssistModels';
import { Result } from '../model/WeiboModels';
import { ComposeAssistLimits } from '../common/constants/ComposeAssistLimits';
import { SocialRichTextCache, socialRichTextCache } from './SocialRichTextCache';
import { weiboRepository } from './WeiboRepository';

export interface SocialEmotionRepository {
  composeEmotions(): Promise<Result<ComposeAssistPage>>;
}

/** Public, account-independent directory. One request shared by all visible rich texts. */
@ObservedV2
export class SocialEmotionCatalog {
  @Trace revision: number = 0;
  private loading: boolean = false;
  private nextAttempt: number = 0;
  private readonly repository: SocialEmotionRepository;
  private readonly cache: SocialRichTextCache;

  constructor(repository: SocialEmotionRepository = weiboRepository, cache: SocialRichTextCache = socialRichTextCache) {
    this.repository = repository;
    this.cache = cache;
  }

  async ensureLoaded(): Promise<void> {
    if (this.loading || Date.now() < this.nextAttempt) { return; }
    this.loading = true;
    this.nextAttempt = Date.now() + ComposeAssistLimits.EMOTION_RETRY_MS;
    try {
      const result: Result<ComposeAssistPage> = await this.repository.composeEmotions();
      if (!result.success || result.data === undefined || result.data.items.length === 0) { return; }
      this.cache.setEmotions(result.data.items);
      this.nextAttempt = Date.now() + ComposeAssistLimits.EMOTION_TTL_MS;
      this.revision++;
    } catch (_) {
      // Keep readable markers (or the last directory) when offline; no request loop.
    } finally {
      this.loading = false;
    }
  }
}

export const socialEmotionCatalog: SocialEmotionCatalog = new SocialEmotionCatalog();
