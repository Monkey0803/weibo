import { confirmRemoval } from '../common/components/ConfirmRemoval';
import { SettingsSwitchRow } from './SettingsSwitchRow';
import { readingStore } from '../service/ReadingStore';
import { ReadingSection } from './ReadingSection';
import { AppIconName } from '../common/constants/AppIconName';
import { AppTextStyle, AppTextRole } from '../common/styles/AppVisualStyles';
/* 交互与隐私：设备能力相关的开关与就近提示。 */
import { common } from '@kit.AbilityKit';
import { appSettings } from '../model/AppSettings';
import { settingsViewModel } from '../viewmodel/SettingsViewModel';
import { antiPeep } from '../service/AntiPeep';
import { gripSensor } from '../service/GripSensor';
import { safeArea } from '../service/SafeAreaController';
import { CommonConstants } from '../common/constants/CommonConstants';
import { scrollers } from '../service/ScrollerRegistry';
import { ResponsiveContent } from './ResponsiveContent';

@ComponentV2
export struct SettingsPrivacyView {
  @Local switchRevision: number = 0;

  private changeReading(value: boolean): void {
    // Recreate the native switch from committed state while confirmation is pending.
    this.switchRevision++;
    if (value || !readingStore.hasReadingData()) {
      readingStore.enable(value);
      return;
    }
    const revision = readingStore.accountRevision;
    confirmRemoval(this.getUIContext(), $r('app.string.reading_disable'), $r('app.string.reading_clear_message'),
      $r('app.string.reading_disable'), (): void => {
        if (revision === readingStore.accountRevision) { readingStore.enable(false); }
      });
  }

  @Param navPathStack: NavPathStack = new NavPathStack();
  @Local viewportHeightVp: number = 0;
  @Local contentHeightVp: number = 0;
  private hostContext(): common.UIAbilityContext {
    const context: common.Context | undefined = this.getUIContext().getHostContext();
    return context as common.UIAbilityContext;
  }

  @Builder
  SectionTitle(title: ResourceStr) {
    Text(title)
      .attributeModifier(new AppTextStyle(AppTextRole.SECTION))
      .fontColor($r('app.color.hm_text_secondary'))
      .margin({ top: $r('app.float.section_gap'), bottom: $r('app.float.space_8'), left: $r('app.float.space_4') })
  }

  build() {
    ResponsiveContent() {
      Scroll(scrollers.settingsPrivacy) {
        Column() {
          Column() {
            Row().height(safeArea.contentTopInsetVp)
            this.SectionTitle($r('app.string.section_interaction'))
            Column() {
              SettingsSwitchRow({ icon: AppIconName.GRIP, title: $r('app.string.row_grip'),
                isOn: appSettings.gripEnabled, onToggle: (value: boolean): void => settingsViewModel.setGripEnabled(value) })
            }
            .width('100%')
            .backgroundColor($r('app.color.hm_card_background'))
            .borderRadius($r('app.float.radius_content_card'))
            if (!gripSensor.supported) {
              Text($r('app.string.aux_grip_unsupported'))
                .attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
                .fontColor($r('app.color.hm_text_secondary'))
                .margin({ top: $r('app.float.space_8'), left: $r('app.float.space_4') })
            }

            this.SectionTitle($r('app.string.reading_title'))
            Column() {
              SettingsSwitchRow({ icon: AppIconName.APPEARANCE, title: $r('app.string.reading_large'),
                isOn: readingStore.data.large, onToggle: (value: boolean): void => readingStore.useLarge(value) })
              ForEach([this.switchRevision], (_revision: number) => {
                SettingsSwitchRow({ icon: AppIconName.VIEW_POST, title: $r('app.string.reading_toggle'),
                  isOn: readingStore.data.enabled, onToggle: (value: boolean): void => this.changeReading(value) })
              }, (revision: number): string => revision.toString())
              ReadingSection({ navPathStack: this.navPathStack })
            }.width('100%').backgroundColor($r('app.color.hm_card_background'))
            .borderRadius($r('app.float.radius_content_card'))
            this.SectionTitle($r('app.string.section_privacy'))
            Column() {
              SettingsSwitchRow({ icon: AppIconName.EYE_OFF, title: $r('app.string.row_antipeep'),
                isOn: appSettings.antiPeepEnabled, onToggle: (value: boolean): void => settingsViewModel.setAntiPeepEnabled(value, this.hostContext()) })
            }
            .width('100%')
            .backgroundColor($r('app.color.hm_card_background'))
            .borderRadius($r('app.float.radius_content_card'))
            if (!antiPeep.supported) {
              Text($r('app.string.aux_antipeep_unsupported'))
                .attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
                .fontColor($r('app.color.hm_text_secondary'))
                .margin({ top: $r('app.float.space_8'), left: $r('app.float.space_4') })
            }
            Row().height($r('app.float.space_16')).flexShrink(0)
          }
          .width('100%')
          .padding({ left: $r('app.float.page_gutter'), right: $r('app.float.page_gutter'),
            bottom: safeArea.bottomInsetVp })
          .flexShrink(0)
          .alignItems(HorizontalAlign.Start)
          .onAreaChange((_oldArea: Area, newArea: Area) => this.contentHeightVp = Number(newArea.height))
          Row().height(CommonConstants.shortContentEndOffset(this.viewportHeightVp, this.contentHeightVp))
            .flexShrink(0)
        }
        .width('100%')
      }
      .width('100%')
      .height('100%')
      .onAreaChange((_oldArea: Area, newArea: Area) => this.viewportHeightVp = Number(newArea.height))
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
      .clip(false)
      .backgroundColor($r('app.color.hm_page_transparent'))
    }
  }
}
