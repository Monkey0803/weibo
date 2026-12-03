import { describe, expect, it } from '@ohos/hypium';
import { SocialRichTextCache } from '../../../main/ets/service/SocialRichTextCache';
import { SocialTextParser } from '../../../main/ets/service/SocialTextParser';

export default function socialRichTextCacheTest(): void {
  describe('SocialRichTextCache', (): void => {
    it('rebuilds_equal_length_plain_spans_when_virtual_row_content_changes', 0, (): void => {
      const cache: SocialRichTextCache = new SocialRichTextCache();
      const oldParts = cache.parts('第25条回复', []);
      const nextParts = cache.parts('第47条回复', []);
      expect(oldParts[0].key === nextParts[0].key).assertFalse();
      expect(nextParts[0].text).assertEqual('第47条回复');
      expect(cache.parts('第47条回复', []) === nextParts).assertTrue();
    });
    it('rebuilds_same_label_entity_when_link_target_changes', 0, (): void => {
      const cache: SocialRichTextCache = new SocialRichTextCache();
      const oldContent = SocialTextParser.parse('', '<a href="https://example.com/one">链接</a>');
      const nextContent = SocialTextParser.parse('', '<a href="https://example.com/two">链接</a>');
      const oldParts = cache.parts(oldContent.text, oldContent.entities);
      const nextParts = cache.parts(nextContent.text, nextContent.entities);
      expect(oldParts[0].text).assertEqual(nextParts[0].text);
      expect(oldParts[0].key === nextParts[0].key).assertFalse();
      expect(nextParts[0].entity?.url).assertEqual('https://example.com/two');
    });
    it('keeps_stable_keys_for_identical_content_after_cache_clear', 0, (): void => {
      const cache: SocialRichTextCache = new SocialRichTextCache();
      const first = cache.parts('相同内容', []);
      cache.clear();
      expect(cache.parts('相同内容', [])[0].key).assertEqual(first[0].key);
    });
  });
}
