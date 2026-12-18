import { UIAbility, Want, ConfigurationConstant } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { deviceService } from '../../../main/ets/service/DeviceService';
import { fileIo } from '@kit.CoreFileKit';
import { appSettings } from '../../../main/ets/model/AppSettings';
import { settingsStore } from '../../../main/ets/service/SettingsStore';
import { LocaleController } from '../../../main/ets/service/LocaleController';

export default class TestAbility extends UIAbility {
  private widthVp: number = 440;
  private ready: Promise<void> = Promise.resolve();

  onCreate(want: Want): void {
    this.widthVp = Number(want.parameters?.uiWidth ?? 440);
    AppStorage.setOrCreate<string>('ui-screen', String(want.parameters?.uiScreen ?? 'components'));
    AppStorage.setOrCreate<number>('ui-width', this.widthVp);
    AppStorage.setOrCreate<string>('ui-config', String(want.parameters?.uiConfig ?? ''));
    AppStorage.setOrCreate<number>('ui-scale', Number(want.parameters?.uiScale ?? 1));
    this.ready = this.configure(want);
  }

  private async configure(want: Want): Promise<void> {
    await settingsStore.load(this.context);
    const applicationContext = this.context.getApplicationContext();
    const dark: boolean = String(want.parameters?.uiMode ?? 'light') === 'dark';
    applicationContext.setColorMode(dark ? ConfigurationConstant.ColorMode.COLOR_MODE_DARK :
      ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT);
    applicationContext.setFontSizeScale(Number(want.parameters?.uiScale ?? 1));
    appSettings.languageMode = String(want.parameters?.uiLanguage ?? 'zh');
    appSettings.themeColor = String(want.parameters?.uiColor ?? 'pink');
    LocaleController.apply(appSettings.languageMode);
    if (String(want.parameters?.uiBackground ?? 'plain') !== 'photo') {
      appSettings.backgroundImagePath = '';
    }
    const file = fileIo.openSync(this.context.filesDir + '/ui-fixture.svg', fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE);
    const data: Uint8Array = this.context.resourceManager.getMediaContentSync($r('app.media.start_icon').id);
    fileIo.writeSync(file.fd, data.buffer);
    fileIo.closeSync(file);
    AppStorage.setOrCreate<string>('ui-image', 'file://' + this.context.filesDir + '/ui-fixture.svg');
  }

  onWindowStageDestroy(): void {
    deviceService.detach();
  }

  async onWindowStageCreate(windowStage: window.WindowStage): Promise<void> {
    await this.ready;
    const widthPx: number = windowStage.getMainWindowSync().getWindowProperties().windowRect.width;
    if (this.widthVp > 0) { windowStage.setCustomDensity(Math.min(4, widthPx / this.widthVp)); }
    if (AppStorage.get<string>('ui-screen') === 'endurance') {
      await windowStage.getMainWindowSync().setWindowKeepScreenOn(true);
    }
    deviceService.attach(windowStage.getMainWindowSync());
    windowStage.loadContent('testability/pages/Index');
  }
}
