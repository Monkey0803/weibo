import { describe, expect, it } from '@ohos/hypium';
import { SocialTextEntity, SocialTextEntityKind } from '../../../main/ets/model/WeiboModels';
import { SocialRichTextCache } from '../../../main/ets/service/SocialRichTextCache';
import { SocialTextParser } from '../../../main/ets/service/SocialTextParser';

export default function socialRichTextCacheTest(): void {
  describe('SocialRichTextCache', (): void => {
    it('renders_raw_and_html_super_topics_with_the_same_label_and_keeps_surroundings', 0, (): void => {
      const cache: SocialRichTextCache = new SocialRichTextCache();
      const raw = SocialTextParser.parse('前 #猫[超话]# 后 #普通#');
      const html = SocialTextParser.parse('', '前 <a href="/p/index?containerid=100808cat">猫</a> 后 #普通#');
      const rawParts = cache.parts(raw.text, raw.entities);
      const htmlParts = cache.parts(html.text, html.entities);
      expect(rawParts.length).assertEqual(htmlParts.length);
      for (let index: number = 0; index < rawParts.length; index++) {
        expect(rawParts[index].text).assertEqual(htmlParts[index].text);
      }
      expect(rawParts[1].text).assertEqual('猫');
      expect(rawParts[1].entity?.isSuperTopic).assertTrue();
      expect(rawParts[3].text).assertEqual('#普通#');
    });
    it('invalidates_cached_parts_when_only_super_topic_identity_changes', 0, (): void => {
      const cache: SocialRichTextCache = new SocialRichTextCache();
      const ordinary = new SocialTextEntity(SocialTextEntityKind.TOPIC, 0, 1, '猫', '猫');
      const superTopic = new SocialTextEntity(SocialTextEntityKind.TOPIC, 0, 1, '猫', '猫', '', '', true);
      const before = cache.parts('猫', [ordinary]);
      const after = cache.parts('猫', [superTopic]);
      expect(before[0].key === after[0].key).assertFalse();
      expect(after[0].entity?.isSuperTopic).assertTrue();
    });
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
