import { describe, it, expect } from '@ohos/hypium';
import { abilityDelegatorRegistry } from '@kit.TestKit';
import { window } from '@kit.ArkUI';
import { appTypographyMetrics } from '../../../main/ets/common/styles/AppTypographyMetrics';

async function waitForUiSpecWindow(): Promise<window.Window> {
  try {
    const delegator = abilityDelegatorRegistry.getAbilityDelegator();
    for (let attempt: number = 0; attempt < 30; attempt++) {
      try {
        const ability = await delegator.getCurrentTopAbility();
        return await window.getLastWindow(ability.context);
      } catch (_err) {
        await new Promise<void>((resolve: () => void): void => { setTimeout(resolve, 100); });
      }
    }
    const ability = await delegator.getCurrentTopAbility();
    return await window.getLastWindow(ability.context);
  } catch (error) {
    console.error('UiTypographyMetrics.test.waitForUiSpecWindow failed');
    throw error as Error;
  }
}

export default function uiTypographyMetricsTest() {
  describe('UiTypographyMetrics', () => {
    it('converts_explicit_vp_resource_back_to_vp', 0, async () => {
      const context = abilityDelegatorRegistry.getAbilityDelegator().getAppContext();
      const mainWindow: window.Window = await waitForUiSpecWindow();
      const uiContext = mainWindow.getUIContext();
      const pixels: number = context.resourceManager.getNumberByName('page_gutter');
      expect(Math.abs(uiContext.px2vp(pixels) - 16) < 0.01).assertTrue();
    });

    it('keeps_unknown_dialog_height_unconstrained', 0, async () => {
      const mainWindow: window.Window = await waitForUiSpecWindow();
      expect(appTypographyMetrics.dialogMessageMaxHeight(mainWindow.getUIContext(), undefined)).assertUndefined();
    });

    it('reserves_both_statistics_lines_at_large_font_sizes', 0, async () => {
      const previousScale: number = appTypographyMetrics.fontScale;
      try {
        appTypographyMetrics.fontScale = 1;
        expect(appTypographyMetrics.statisticsHeight(28, 16, 4, 52)).assertEqual(52);
        appTypographyMetrics.fontScale = 1.3;
        expect(appTypographyMetrics.statisticsHeight(28, 16, 4, 52) >= 61.19).assertTrue();
        appTypographyMetrics.fontScale = 1.75;
        expect(appTypographyMetrics.statisticsHeight(28, 16, 4, 52) >= 81).assertTrue();
      } finally {
        appTypographyMetrics.fontScale = previousScale;
      }
    });
  });
}
