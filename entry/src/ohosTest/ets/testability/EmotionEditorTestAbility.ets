import { Configuration, UIAbility } from '@kit.AbilityKit';
import { KeyboardAvoidMode, window } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { appTypographyMetrics } from '../../../main/ets/common/styles/AppTypographyMetrics';
import { composeEmotionCache } from '../../../main/ets/service/ComposeEmotionCache';
import { imageDiskStorage } from '../../../main/ets/service/ImageResources';
import { socialEmotionCatalog } from '../../../main/ets/service/SocialEmotionCatalog';

const DOMAIN: number = 0x0000;
const TAG: string = 'EmotionEditorTest';

export default class EmotionEditorTestAbility extends UIAbility {
  onCreate(): void {
    imageDiskStorage.initialize(this.context.cacheDir);
    composeEmotionCache.initialize(this.context);
    socialEmotionCatalog.restore();
    appTypographyMetrics.fontScale = this.context.config.fontSizeScale ?? 1;
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.loadContent('testability/pages/EmotionEditorHarness', (error) => {
      if (error.code) {
        hilog.error(DOMAIN, TAG, 'loadContent failed: %{public}d', error.code);
        return;
      }
      windowStage.getMainWindowSync().getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE);
    });
  }

  onConfigurationUpdate(configuration: Configuration): void {
    appTypographyMetrics.fontScale = configuration.fontSizeScale ?? appTypographyMetrics.fontScale;
  }
}
