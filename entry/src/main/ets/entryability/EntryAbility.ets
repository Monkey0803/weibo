import { shortcutRequest } from '../service/ShortcutRequest';
import { shareInbox } from '../service/ShareInbox';
import { readingStorage, readingStore } from '../service/ReadingStore';
import { searchHistoryPreferences } from '../service/SearchHistoryStore';
import { VideoScreenTarget, videoKeepScreenOn } from '../service/VideoKeepScreenOn';
import { appVisibility } from '../service/AppVisibility';
import { composeDraftStore } from '../service/ComposeDraftStore';
import { composeEmotionCache } from '../service/ComposeEmotionCache';
import { imageDiskStorage } from '../service/ImageResources';
import { weiboHttpClient } from '../service/WeiboHttpClient';
import { videoProgress } from '../service/VideoProgressService';
import { VideoProgressPreferencesStorage } from '../service/VideoProgressPreferencesStorage';
import { appTypographyMetrics } from '../common/styles/AppTypographyMetrics';
import { AbilityConstant, Configuration, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { safeArea } from '../service/SafeAreaController';
import { fullscreenSystemBars } from '../service/FullscreenSystemBarController';
import { deviceService } from '../service/DeviceService';

const DOMAIN: number = 0x0000;
const TAG: string = 'HdsEntry';

class MainVideoScreen implements VideoScreenTarget {
  private readonly target: window.Window;

  constructor(target: window.Window) { this.target = target; }

  read(): boolean {
    try {
      return this.target.getWindowProperties().isKeepScreenOn;
    } catch (error) {
      console.error('EntryAbility.read failed');
      throw error as Error;
    }
  }

  write(keep: boolean): Promise<void> {
    try {
      return this.target.setWindowKeepScreenOn(keep);
    } catch (error) {
      console.error('EntryAbility.write failed');
      throw error as Error;
    }
  }
}

export default class EntryAbility extends UIAbility {
  private mainWindow: window.Window | undefined = undefined;

  private updateWindowBackground(): void {
    if (this.mainWindow === undefined) {
      return;
    }
    try {
      const colorValue: number =
        this.context.resourceManager.getColorSync($r('app.color.start_window_background').id);
      const backgroundColor: string = '#' + (colorValue >>> 0).toString(16).padStart(8, '0').toUpperCase();
      if (canIUse('SystemCapability.WindowManager.WindowManager.Core')) {
        this.mainWindow.setWindowBackgroundColor(backgroundColor);
      }
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.error(DOMAIN, TAG, 'updateWindowBackground failed: %{public}d', error.code);
    }
  }

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    shareInbox.receive(want);
    shortcutRequest.receive(want);
    imageDiskStorage.initialize(this.context.cacheDir);
    composeDraftStore.initialize(this.context);
    composeEmotionCache.initialize(this.context);
    searchHistoryPreferences.initialize(this.context);
    readingStorage.initialize(this.context);
    readingStore.setAccount('');
    const resources = this.context.resourceManager;
    weiboHttpClient.setRateLimitMessageProvider((): string => resources.getStringByNameSync('error_rate_limited'));
    videoProgress.initialize(new VideoProgressPreferencesStorage(this.context));
    appTypographyMetrics.fontScale = this.context.config.fontSizeScale ?? 1;
    // 主题由设置页控制；这里先跟随系统，恢复订阅后由 ThemeController 覆盖。
    try {
      this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'setColorMode failed');
    }
  }

  onNewWant(want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    shareInbox.receive(want);
    shortcutRequest.receive(want);
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(DOMAIN, TAG, 'loadContent failed: %{public}d', err.code);
        return;
      }
      const mainWindow: window.Window = windowStage.getMainWindowSync();
      this.mainWindow = mainWindow;
      videoKeepScreenOn.attach(new MainVideoScreen(mainWindow));
      // 全局沉浸：内容延伸至系统栏区域。
      mainWindow.setWindowLayoutFullScreen(true).catch((e: BusinessError) => {
        hilog.error(DOMAIN, TAG, 'setWindowLayoutFullScreen failed: %{public}d', e.code);
      });
      // 全屏沉浸：读取系统状态栏 / 导航条高度，供页面内容与悬浮页签栏动态避让。
      safeArea.attach(this.context, mainWindow);
      deviceService.attach(mainWindow);
      // 窗口底色与页面主题一致，避免启动和页面切换时闪出错误颜色。
      this.updateWindowBackground();
    });
  }

  onConfigurationUpdate(configuration: Configuration): void {
    appTypographyMetrics.fontScale = configuration.fontSizeScale ?? appTypographyMetrics.fontScale;
    this.updateWindowBackground();
  }

  /** 接续恢复不会调用 onWindowStageCreate，仍须加载首页并初始化窗口。 */
  onWindowStageRestore(windowStage: window.WindowStage): void {
    this.onWindowStageCreate(windowStage);
  }

  onWindowStageDestroy(): void {
    deviceService.detach();
    safeArea.detach();
    videoKeepScreenOn.detach();
    this.mainWindow = undefined;
  }

  onForeground(): void {
    appVisibility.foreground = true;
    videoKeepScreenOn.sync();
  }

  onBackground(): void {
    appVisibility.foreground = false;
    videoKeepScreenOn.sync();
    videoProgress.flush();
  }

  onDestroy(): void {
    shareInbox.clear();
    videoProgress.flush();
    fullscreenSystemBars.reset();
    deviceService.detach();
    safeArea.detach();
    videoKeepScreenOn.detach();
    this.mainWindow = undefined;
    hilog.info(DOMAIN, TAG, 'onDestroy');
  }
}
