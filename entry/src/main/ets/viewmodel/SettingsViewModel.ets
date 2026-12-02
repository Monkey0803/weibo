import { imageFileCache } from '../service/ImageResources';
import { IMAGE_QUALITY_OPTIONS, IMAGE_CACHE_SIZE_OPTIONS } from '../model/SettingsOptions';
/*
 * SettingsViewModel.ets — 设置的装配与副作用（@ObservedV2）。
 *
 * 界面只读 appSettings 的字段；任何一次用户改动都经由这里：写状态 → 应用副作用 → 落盘。
 */

import { common } from '@kit.AbilityKit';
import { appSettings } from '../model/AppSettings';
import { settingsStore } from '../service/SettingsStore';
import { ThemeController } from '../service/ThemeController';
import { LocaleController } from '../service/LocaleController';
import { MaterialController, WeiboMaterialComputeLevel, WeiboMaterialRuntimeState } from '../service/MaterialController';
import { tabBarScrollController } from '../service/TabBarScrollController';
import { antiPeep } from '../service/AntiPeep';
import { gripSensor } from '../service/GripSensor';
import { backgroundImageService, BackgroundPickResult } from '../service/BackgroundImageService';
import { BackgroundPickOutcome } from '../common/constants/SettingsConstants';

@ObservedV2
export class SettingsViewModel {
  /** 本机是否支持沉浸式材质（设置页可据此提示降级）。 */
  @Trace immersiveSupported: boolean = true;
  /** 应用级（全局）沉浸光感状态说明（default / enable / disable，来自 module.json5 metadata）。 */
  @Trace stateCaption: ResourceStr = '';
  /** 设备材质等级说明（高 / 中 / 低算力，由设备决定、只能查不能设）。 */
  @Trace levelCaption: ResourceStr = '';
  /** 防止连续点击重复打开系统图库。 */
  @Trace backgroundPickerActive: boolean = false;

  /** 启动时装配：恢复落盘设置 → 应用主题与语言 → 恢复防窥订阅（不弹窗）。 */
  init(context: common.Context): void {
    this.load(context);
  }

  private async load(context: common.Context): Promise<void> {
    await settingsStore.load(context);
    this.applyImageCache();
    if (appSettings.backgroundImagePath.length > 0 &&
      !backgroundImageService.exists(appSettings.backgroundImagePath)) {
      appSettings.backgroundImagePath = '';
      settingsStore.save();
    }
    tabBarScrollController.sync(appSettings.tabBarAutoHide);
    ThemeController.apply(context, appSettings.themeMode);
    LocaleController.apply(appSettings.languageMode);
    this.immersiveSupported = MaterialController.immersiveSupported();
    this.stateCaption = SettingsViewModel.stateCaptionOf(MaterialController.materialState());
    this.levelCaption = SettingsViewModel.levelCaptionOf(MaterialController.globalLevel());
    gripSensor.setEnabled(appSettings.gripEnabled);
    if (appSettings.antiPeepEnabled) {
      await antiPeep.setEnabled(true);
    }
  }

  /**
   * 应用级状态文案：三态各有含义，不能简单写成"开 / 关"。
   * DEFAULT 下只有弹窗与文本菜单默认开材质；ENABLE 下系统清单内的组件默认开启
   * （Popup / Tips / Button 不在清单内，仍需组件级显式设置）。
   */
  private static stateCaptionOf(state: WeiboMaterialRuntimeState): ResourceStr {
    if (state === WeiboMaterialRuntimeState.ENABLE) {
      return $r('app.string.aux_material_state_enable');
    }
    if (state === WeiboMaterialRuntimeState.DISABLE) {
      return $r('app.string.aux_material_state_disable');
    }
    return $r('app.string.aux_material_state_default');
  }

  /**
   * 材质等级文案：uiMaterial 的 MaterialLevel 只有三档，由设备算力决定、应用无法设置，
   * 所以这里只做展示（排查"为什么这台机器效果不一样"时先看它）。
   */
  private static levelCaptionOf(level: WeiboMaterialComputeLevel): ResourceStr {
    if (level === WeiboMaterialComputeLevel.EXQUISITE) {
      return $r('app.string.aux_material_level_high');
    }
    if (level === WeiboMaterialComputeLevel.GENTLE) {
      return $r('app.string.aux_material_level_mid');
    }
    return $r('app.string.aux_material_level_low');
  }

  setTheme(context: common.Context, id: string): void {
    appSettings.themeMode = id;
    ThemeController.apply(context, id);
    settingsStore.save();
  }

  setThemeColor(id: string): void {
    appSettings.themeColor = id;
    MaterialController.invalidateThemeColor();
    settingsStore.save();
  }

  async pickBackgroundImage(context: common.Context): Promise<BackgroundPickOutcome> {
    if (this.backgroundPickerActive) {
      return BackgroundPickOutcome.CANCELLED;
    }
    this.backgroundPickerActive = true;
    const result: BackgroundPickResult = await backgroundImageService.pick(context);
    this.backgroundPickerActive = false;
    if (result.failed) {
      return BackgroundPickOutcome.FAILED;
    }
    if (result.path.length === 0) {
      return BackgroundPickOutcome.CANCELLED;
    }
    const previous: string = appSettings.backgroundImagePath;
    appSettings.backgroundImagePath = result.path;
    settingsStore.save();
    if (previous.length > 0 && previous !== result.path) {
      backgroundImageService.remove(context, previous);
    }
    return BackgroundPickOutcome.APPLIED;
  }

  clearBackgroundImage(context: common.Context): void {
    const previous: string = appSettings.backgroundImagePath;
    appSettings.backgroundImagePath = '';
    settingsStore.save();
    if (previous.length > 0) {
      backgroundImageService.remove(context, previous);
    }
  }

  setLanguage(id: string): void {
    appSettings.languageMode = id;
    LocaleController.apply(id);
    settingsStore.save();
  }

  setImmersiveOn(value: boolean): void {
    appSettings.immersiveOn = value;
    settingsStore.save();
  }

  setLightEffectEnabled(value: boolean): void {
    appSettings.lightEffectEnabled = value;
    settingsStore.save();
  }

  setTitleBarAutoHide(value: boolean): void {
    appSettings.titleBarAutoHide = value;
    settingsStore.save();
  }

  setTabBarAutoHide(value: boolean): void {
    appSettings.tabBarAutoHide = value;
    tabBarScrollController.sync(value);
    settingsStore.save();
  }

  setMaterialType(id: string): void {
    appSettings.materialType = id;
    settingsStore.save();
  }

  setMaterialLevel(id: string): void {
    appSettings.materialLevel = id;
    settingsStore.save();
  }

  setCardGlowEnabled(value: boolean): void {
    appSettings.cardGlowEnabled = value;
    settingsStore.save();
  }

  setCardGlowIntensity(id: string): void {
    appSettings.cardGlowIntensity = id;
    settingsStore.save();
  }

  setCardGlowPalette(id: string): void {
    appSettings.cardGlowPalette = id;
    settingsStore.save();
  }

  setImageQuality(id: string): void {
    appSettings.imageQuality = IMAGE_QUALITY_OPTIONS.normalize(id); settingsStore.save();
  }
  setImageCacheEnabled(value: boolean): void {
    appSettings.imageCacheEnabled = value; this.applyImageCache(); settingsStore.save();
  }
  setImageCacheSize(id: string): void {
    appSettings.imageCacheSize = IMAGE_CACHE_SIZE_OPTIONS.normalize(id); this.applyImageCache(); settingsStore.save();
  }
  private applyImageCache(): void {
    imageFileCache.configure(appSettings.imageCacheEnabled, Number(appSettings.imageCacheSize) * 1024 * 1024);
  }

  setVideoPlaybackRate(id: string): void {
    appSettings.videoPlaybackRate = id;
    settingsStore.save();
  }

  setGripEnabled(value: boolean): void {
    appSettings.gripEnabled = value;
    // 开关即订阅开关：开启时订阅 holdingHandChanged，关闭时 off。
    gripSensor.setEnabled(value);
    settingsStore.save();
  }

  setAntiPeepEnabled(value: boolean, context: common.UIAbilityContext): void {
    appSettings.antiPeepEnabled = value;
    this.applyAntiPeep(value, context);
    settingsStore.save();
  }

  private async applyAntiPeep(value: boolean, context: common.UIAbilityContext): Promise<void> {
    await antiPeep.setEnabled(value, context);
  }
}

/** 全局唯一 ViewModel。 */
export const settingsViewModel: SettingsViewModel = new SettingsViewModel();
