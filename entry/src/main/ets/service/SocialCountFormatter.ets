import { i18n, intl } from '@kit.LocalizationKit';
import { AppLanguage } from '../common/constants/SettingsConstants';

/** 将互动计数按应用语言压缩为适合卡片展示的短文本。 */
export class SocialCountFormatter {
  private static readonly ZH_FORMATTER: intl.NumberFormat = new intl.NumberFormat('zh-Hans', {
    notation: 'compact',
    compactDisplay: 'short',
    maximumFractionDigits: 1
  });
  private static readonly EN_FORMATTER: intl.NumberFormat = new intl.NumberFormat('en', {
    notation: 'compact',
    compactDisplay: 'short',
    maximumFractionDigits: 1
  });

  private static locale(languageMode: string): string {
    if (languageMode === AppLanguage.ZH) {
      return 'zh-Hans';
    }
    if (languageMode === AppLanguage.EN) {
      return 'en';
    }
    const systemLanguage: string = i18n.System.getSystemLanguage();
    return systemLanguage.indexOf('zh') === 0 ? 'zh-Hans' : 'en';
  }

  static format(count: number, languageMode: string): string {
    const safeCount: number = Number.isFinite(count) ? Math.max(0, Math.floor(count)) : 0;
    try {
      const formatter: intl.NumberFormat = SocialCountFormatter.locale(languageMode) === 'zh-Hans' ?
        SocialCountFormatter.ZH_FORMATTER : SocialCountFormatter.EN_FORMATTER;
      return formatter.format(safeCount);
    } catch (_err) {
      return safeCount.toString();
    }
  }
}
