/*
 * SettingsOptions.ets — 设置项选项表（ChoiceSet）。
 *
 * 每一项只存**语义 id**（来自 common/constants/SettingsConstants 的 enum，不是枚举数值）：
 * 状态文件可读，SDK 枚举重排也不会错位；读到旧值 / 脏值统一退回默认项。控件（下拉菜单）只认 label。
 */

import {
  HomeFeedPreference,
  ThemeMode,
  ThemeColor,
  AppLanguage,
  MaterialKind,
  MaterialGrade,
  CardGlowIntensity,
  CardGlowPalette,
  VideoPlaybackRate
} from '../common/constants/SettingsConstants';

/** 一个可选项：语义 id + 展示文案。 */
export class ChoiceOption {
  readonly id: string;
  readonly label: ResourceStr;

  constructor(id: string, label: ResourceStr) {
    this.id = id;
    this.label = label;
  }
}

/** 一张选项表：选项 + 默认项 + 归一 / 查下标 / 取文案。 */
export class ChoiceSet {
  readonly options: ChoiceOption[];
  readonly defaultValue: string;

  constructor(options: ChoiceOption[], defaultValue: string) {
    this.options = options;
    this.defaultValue = defaultValue;
  }

  /** 语义 id 在表里的下标；未知 id 返回默认项下标。 */
  indexOf(id: string): number {
    for (let i = 0; i < this.options.length; i += 1) {
      if (this.options[i].id === id) {
        return i;
      }
    }
    return this.indexOf(this.defaultValue);
  }

  /** 下标对应文案；越界退回默认项文案。 */
  labelAtIndex(index: number): ResourceStr {
    const safe: number = (index >= 0 && index < this.options.length) ? index : 0;
    return this.options[safe].label;
  }

  /** 语义 id 归一：认得出就保留，认不出退回默认项。 */
  normalize(id: string): string {
    for (let i = 0; i < this.options.length; i += 1) {
      if (this.options[i].id === id) {
        return id;
      }
    }
    return this.defaultValue;
  }

  /** 当前 id 对应的文案。 */
  labelOf(id: string): ResourceStr {
    return this.labelAtIndex(this.indexOf(id));
  }
}

export const HOME_FEED_OPTIONS: ChoiceSet = new ChoiceSet([
  new ChoiceOption(HomeFeedPreference.HOT, $r('app.string.feed_hot')),
  new ChoiceOption(HomeFeedPreference.FOLLOWING, $r('app.string.feed_following'))
], HomeFeedPreference.HOT);

/** 主题：跟随系统 / 浅色 / 深色。 */
export const THEME_OPTIONS: ChoiceSet = new ChoiceSet([
  new ChoiceOption(ThemeMode.SYSTEM, $r('app.string.opt_follow_system')),
  new ChoiceOption(ThemeMode.LIGHT, $r('app.string.opt_light')),
  new ChoiceOption(ThemeMode.DARK, $r('app.string.opt_dark'))
], ThemeMode.SYSTEM);

/** 应用强调色。 */
export const THEME_COLOR_OPTIONS: ChoiceSet = new ChoiceSet([
  new ChoiceOption(ThemeColor.TEAL, $r('app.string.opt_theme_color_teal')),
  new ChoiceOption(ThemeColor.BLUE, $r('app.string.opt_theme_color_blue')),
  new ChoiceOption(ThemeColor.PURPLE, $r('app.string.opt_theme_color_purple')),
  new ChoiceOption(ThemeColor.PINK, $r('app.string.opt_theme_color_pink')),
  new ChoiceOption(ThemeColor.ORANGE, $r('app.string.opt_theme_color_orange'))
], ThemeColor.TEAL);

/** 语言：跟随系统 / 简体中文 / 英语。 */
export const LANGUAGE_OPTIONS: ChoiceSet = new ChoiceSet([
  new ChoiceOption(AppLanguage.SYSTEM, $r('app.string.opt_follow_system')),
  new ChoiceOption(AppLanguage.ZH, $r('app.string.opt_chinese')),
  new ChoiceOption(AppLanguage.EN, $r('app.string.opt_english'))
], AppLanguage.SYSTEM);

/** 材质类型：自适应 / 沉浸式 / 无材质效果（对应 hdsMaterial.MaterialType）。 */
export const MATERIAL_TYPE_OPTIONS: ChoiceSet = new ChoiceSet([
  new ChoiceOption(MaterialKind.ADAPTIVE, $r('app.string.opt_material_adaptive')),
  new ChoiceOption(MaterialKind.IMMERSIVE, $r('app.string.opt_material_immersive')),
  new ChoiceOption(MaterialKind.NONE, $r('app.string.opt_material_none'))
], MaterialKind.ADAPTIVE);

/** 沉浸光感材质：四档（对应 hdsMaterial.MaterialLevel）。 */
export const MATERIAL_LEVEL_OPTIONS: ChoiceSet = new ChoiceSet([
  new ChoiceOption(MaterialGrade.EXQUISITE, $r('app.string.opt_level_exquisite')),
  new ChoiceOption(MaterialGrade.GENTLE, $r('app.string.opt_level_gentle')),
  new ChoiceOption(MaterialGrade.SMOOTH, $r('app.string.opt_level_smooth')),
  new ChoiceOption(MaterialGrade.ADAPTIVE, $r('app.string.opt_level_adaptive'))
], MaterialGrade.ADAPTIVE);

/** 卡片光感强度：柔和 / 标准 / 鲜明。 */
export const CARD_GLOW_INTENSITY_OPTIONS: ChoiceSet = new ChoiceSet([
  new ChoiceOption(CardGlowIntensity.SOFT, $r('app.string.opt_card_glow_soft')),
  new ChoiceOption(CardGlowIntensity.STANDARD, $r('app.string.opt_card_glow_standard')),
  new ChoiceOption(CardGlowIntensity.VIVID, $r('app.string.opt_card_glow_vivid'))
], CardGlowIntensity.SOFT);

/** 卡片光感配色：跟随主题 / 冷色 / 暖色。 */
export const CARD_GLOW_PALETTE_OPTIONS: ChoiceSet = new ChoiceSet([
  new ChoiceOption(CardGlowPalette.THEME, $r('app.string.opt_card_glow_theme')),
  new ChoiceOption(CardGlowPalette.COOL, $r('app.string.opt_card_glow_cool')),
  new ChoiceOption(CardGlowPalette.WARM, $r('app.string.opt_card_glow_warm'))
], CardGlowPalette.THEME);

/** 视频默认播放倍速。1.5 倍速从 API 22 起支持，工程最低兼容 API 为 23。 */
export const VIDEO_PLAYBACK_RATE_OPTIONS: ChoiceSet = new ChoiceSet([
  new ChoiceOption(VideoPlaybackRate.RATE_0_75, $r('app.string.opt_video_speed_0_75')),
  new ChoiceOption(VideoPlaybackRate.RATE_1_00, $r('app.string.opt_video_speed_1_00')),
  new ChoiceOption(VideoPlaybackRate.RATE_1_25, $r('app.string.opt_video_speed_1_25')),
  new ChoiceOption(VideoPlaybackRate.RATE_1_50, $r('app.string.opt_video_speed_1_50')),
  new ChoiceOption(VideoPlaybackRate.RATE_2_00, $r('app.string.opt_video_speed_2_00'))
], VideoPlaybackRate.RATE_1_00);

/** 图片加载策略与磁盘配额，均保存语义值。 */
export const IMAGE_QUALITY_OPTIONS: ChoiceSet = new ChoiceSet([
  new ChoiceOption('balanced', $r('app.string.image_mode_balanced')),
  new ChoiceOption('quality', $r('app.string.image_mode_quality')),
  new ChoiceOption('economy', $r('app.string.image_mode_economy'))
], 'balanced');
export const IMAGE_CACHE_SIZE_OPTIONS: ChoiceSet = new ChoiceSet([
  new ChoiceOption('100', $r('app.string.image_cache_100')),
  new ChoiceOption('300', $r('app.string.image_cache_300')),
  new ChoiceOption('500', $r('app.string.image_cache_500'))
], '300');
