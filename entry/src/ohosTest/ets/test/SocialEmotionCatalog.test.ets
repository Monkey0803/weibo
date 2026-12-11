import { describe, expect, it } from '@ohos/hypium';
import { ComposeAssistItem, ComposeAssistKind, ComposeAssistPage } from '../../../main/ets/model/ComposeAssistModels';
import { PageResult, Result, WeiboUser } from '../../../main/ets/model/WeiboModels';
import { ComposeEmotionRecord, ComposeEmotionStorage } from '../../../main/ets/service/ComposeEmotionCache';
import { ComposeAssistRepository, ComposeAssistViewModel } from '../../../main/ets/viewmodel/ComposeAssistViewModel';
import { SocialEmotionCatalog, SocialEmotionRepository } from '../../../main/ets/service/SocialEmotionCatalog';
import { SocialRichTextCache } from '../../../main/ets/service/SocialRichTextCache';

class SocialEmotionTestRepository implements SocialEmotionRepository, ComposeAssistRepository {
  calls: number = 0;
  fail: boolean = false;
  async composeEmotions(): Promise<Result<ComposeAssistPage>> {
    this.calls++;
    if (this.fail) { throw new Error('offline'); }
    return Result.ok<ComposeAssistPage>(new ComposeAssistPage([
      new ComposeAssistItem('[浪]', '[浪]', '[浪]', 'https://h5.sinaimg.cn/lang.png'),
      new ComposeAssistItem('[旧]', '[旧]', '[旧]', 'https://h5.sinaimg.cn/old.png', '_', false)
    ]));
  }
  async searchUsers(_keyword: string, _page: number): Promise<Result<PageResult<WeiboUser>>> {
    return Result.fail<PageResult<WeiboUser>>('');
  }
  async searchComposeTopics(_keyword: string, _page: number): Promise<Result<ComposeAssistPage>> {
    return Result.fail<ComposeAssistPage>('');
  }
}

class SocialEmotionTestStorage implements ComposeEmotionStorage {
  record: ComposeEmotionRecord = new ComposeEmotionRecord();
  read(accountId: string): ComposeEmotionRecord {
    expect(accountId).assertEqual('');
    return this.record;
  }
  write(record: ComposeEmotionRecord): void {
    expect(record.accountId).assertEqual('');
    this.record = record;
  }
}

export default function socialEmotionCatalogTest(): void {
  describe('SocialEmotionCatalog', (): void => {
    it('coalesces_concurrent_loads_and_reuses_the_loaded_directory', 0, async (): Promise<void> => {
      const repository: SocialEmotionTestRepository = new SocialEmotionTestRepository();
      const cache: SocialRichTextCache = new SocialRichTextCache();
      const catalog: SocialEmotionCatalog = new SocialEmotionCatalog(repository, cache);
      const pending: Promise<void> = catalog.ensureLoaded();
      await catalog.ensureLoaded();
      await pending;
      await catalog.ensureLoaded();
      expect(repository.calls).assertEqual(1);
      expect(catalog.revision).assertEqual(1);
      expect(cache.parts('[浪]', [])[0].imageUrl).assertEqual('https://h5.sinaimg.cn/lang.png');
    });
    it('preserves_markers_and_bounds_retries_when_offline', 0, async (): Promise<void> => {
      const repository: SocialEmotionTestRepository = new SocialEmotionTestRepository();
      repository.fail = true;
      const cache: SocialRichTextCache = new SocialRichTextCache();
      const catalog: SocialEmotionCatalog = new SocialEmotionCatalog(repository, cache);
      await catalog.ensureLoaded();
      await catalog.ensureLoaded();
      expect(repository.calls).assertEqual(1);
      expect(catalog.revision).assertEqual(0);
      expect(cache.parts('[浪]', [])[0].text).assertEqual('[浪]');
      expect(cache.parts('[浪]', [])[0].imageUrl).assertEqual('');
    });
    it('shares_pending_directory_with_picker_and_keeps_hidden_emotions_in_reading', 0, async (): Promise<void> => {
      const repository: SocialEmotionTestRepository = new SocialEmotionTestRepository();
      const cache: SocialRichTextCache = new SocialRichTextCache();
      const catalog: SocialEmotionCatalog = new SocialEmotionCatalog(repository, cache);
      const model: ComposeAssistViewModel = new ComposeAssistViewModel(undefined, repository, catalog);
      const reading: Promise<void> = catalog.ensureLoaded();
      model.open(ComposeAssistKind.EMOTIONS);
      await reading;
      await Promise.resolve();
      expect(repository.calls).assertEqual(1);
      expect(model.items.length).assertEqual(1);
      expect(model.categories.includes('_')).assertFalse();
      expect(cache.parts('[旧]', [])[0].imageUrl).assertEqual('https://h5.sinaimg.cn/old.png');
      model.close();
    });
    it('restores_full_public_directory_on_offline_cold_start_and_retains_it_after_stale_refresh', 0, async (): Promise<void> => {
      const repository: SocialEmotionTestRepository = new SocialEmotionTestRepository();
      const storage: SocialEmotionTestStorage = new SocialEmotionTestStorage();
      const online: SocialEmotionCatalog = new SocialEmotionCatalog(repository, new SocialRichTextCache(), storage);
      await online.ensureLoaded();
      expect(storage.record.items.length).assertEqual(2);
      repository.fail = true;
      const cache: SocialRichTextCache = new SocialRichTextCache();
      const restarted: SocialEmotionCatalog = new SocialEmotionCatalog(repository, cache, storage);
      restarted.restore();
      await restarted.ensureLoaded();
      expect(repository.calls).assertEqual(1);
      expect(cache.parts('[旧]', [])[0].imageUrl).assertEqual('https://h5.sinaimg.cn/old.png');
      storage.record.updatedAt = 0;
      const stale: SocialEmotionCatalog = new SocialEmotionCatalog(repository, cache, storage);
      stale.restore();
      await stale.ensureLoaded();
      expect(repository.calls).assertEqual(2);
      expect(stale.items.length).assertEqual(2);
    });
  });
}
