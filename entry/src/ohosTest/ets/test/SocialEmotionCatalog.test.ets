import { describe, expect, it } from '@ohos/hypium';
import { ComposeAssistItem, ComposeAssistPage } from '../../../main/ets/model/ComposeAssistModels';
import { Result } from '../../../main/ets/model/WeiboModels';
import { SocialEmotionCatalog, SocialEmotionRepository } from '../../../main/ets/service/SocialEmotionCatalog';
import { SocialRichTextCache } from '../../../main/ets/service/SocialRichTextCache';

class SocialEmotionTestRepository implements SocialEmotionRepository {
  calls: number = 0;
  fail: boolean = false;
  async composeEmotions(): Promise<Result<ComposeAssistPage>> {
    this.calls++;
    if (this.fail) { throw new Error('offline'); }
    return Result.ok<ComposeAssistPage>(new ComposeAssistPage([
      new ComposeAssistItem('[浪]', '[浪]', '[浪]', 'https://h5.sinaimg.cn/lang.png')
    ]));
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
  });
}
