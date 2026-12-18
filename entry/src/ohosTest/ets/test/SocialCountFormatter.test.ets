import { describe, it, expect } from '@ohos/hypium';
import { SocialCountFormatter } from '../../../main/ets/service/SocialCountFormatter';
import { AppLanguage } from '../../../main/ets/common/constants/SettingsConstants';

export default function socialCountFormatterTest() {
  describe('SocialCountFormatter', () => {
    it('keeps_small_counts_unabridged', 0, () => {
      expect(SocialCountFormatter.format(0, AppLanguage.ZH)).assertEqual('0');
      expect(SocialCountFormatter.format(9999, AppLanguage.ZH)).assertEqual('9999');
      expect(SocialCountFormatter.format(-1, AppLanguage.ZH)).assertEqual('0');
    });

    it('formats_chinese_compact_counts', 0, () => {
      expect(SocialCountFormatter.format(10000, AppLanguage.ZH)).assertEqual('1万');
      expect(SocialCountFormatter.format(12345, AppLanguage.ZH)).assertEqual('1.2万');
      expect(SocialCountFormatter.format(1000000, AppLanguage.ZH)).assertEqual('100万');
      expect(SocialCountFormatter.format(4791595, AppLanguage.ZH)).assertEqual('479.2万');
      expect(SocialCountFormatter.format(100000000, AppLanguage.ZH)).assertEqual('1亿');
    });

    it('formats_english_compact_counts', 0, () => {
      expect(SocialCountFormatter.format(10000, AppLanguage.EN)).assertEqual('10K');
      expect(SocialCountFormatter.format(1000000, AppLanguage.EN)).assertEqual('1M');
      expect(SocialCountFormatter.format(4791595, AppLanguage.EN)).assertEqual('4.8M');
      expect(SocialCountFormatter.format(100000000, AppLanguage.EN)).assertEqual('100M');
    });

    it('formats_hot_search_heat_without_trailing_zeroes', 0, () => {
      expect(SocialCountFormatter.format(988828, AppLanguage.ZH)).assertEqual('98.9万');
      expect(SocialCountFormatter.format(10000, AppLanguage.ZH)).assertEqual('1万');
      expect(SocialCountFormatter.format(9999, AppLanguage.ZH)).assertEqual('9999');
    });
  });
}
