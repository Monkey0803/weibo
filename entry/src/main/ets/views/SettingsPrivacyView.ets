import { AppIconName } from '../common/constants/AppIconName';
import { AppIcon } from '../common/components/AppIcon';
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
import { ThemeColorController } from '../service/ThemeColorController';

@ComponentV2
export struct SettingsPrivacyView {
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

  @Builder
  SwitchRow(icon: AppIconName, title: ResourceStr, isOn: boolean, toggle: (value: boolean) => void) {
    Row({ space: $r('app.float.icon_text_gap') }) {
      Row({ space: $r('app.float.space_12') }) {
        AppIcon({
          icon: icon,
          iconSize: $r('app.float.icon_primary_size'),
          tint: isOn ? ThemeColorController.brand() : $r('app.color.hm_text_secondary')
        })
        Text(title)
          .attributeModifier(new AppTextStyle(AppTextRole.BODY))
          .fontColor($r('app.color.hm_text_primary'))
          .layoutWeight(1)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }.layoutWeight(1)
      Toggle({ type: ToggleType.Switch, isOn: isOn })
        .selectedColor(ThemeColorController.brand())
        .onChange((value: boolean) => toggle(value))
    }
    .width('100%')
    .constraintSize({ minHeight: $r('app.float.row_single_min_height') })
    .padding({ left: $r('app.float.list_card_padding'), right: $r('app.float.list_card_padding'),
      top: $r('app.float.space_12'), bottom: $r('app.float.space_12') })
  }

  build() {
    ResponsiveContent() {
      Scroll(scrollers.settingsPrivacy) {
        Column() {
          Column() {
            Row().height(safeArea.contentTopInsetVp)
            this.SectionTitle($r('app.string.section_interaction'))
            Column() {
              this.SwitchRow(AppIconName.GRIP, $r('app.string.row_grip'), appSettings.gripEnabled,
                (value: boolean) => settingsViewModel.setGripEnabled(value))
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

            this.SectionTitle($r('app.string.section_privacy'))
            Column() {
              this.SwitchRow(AppIconName.EYE_OFF, $r('app.string.row_antipeep'),
                appSettings.antiPeepEnabled,
                (value: boolean) => settingsViewModel.setAntiPeepEnabled(value, this.hostContext()))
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
            Blank().height($r('app.float.space_16'))
            Blank().height(safeArea.bottomInsetVp)
          }
          .width('100%')
          .padding({ left: $r('app.float.page_gutter'), right: $r('app.float.page_gutter') })
          .alignItems(HorizontalAlign.Start)
          .onAreaChange((_oldArea: Area, newArea: Area) => this.contentHeightVp = Number(newArea.height))
          Blank().height(CommonConstants.shortContentEndOffset(this.viewportHeightVp, this.contentHeightVp))
        }
        .width('100%')
      }
      .width('100%')
      .height('100%')
      .onAreaChange((_oldArea: Area, newArea: Area) => this.viewportHeightVp = Number(newArea.height))
      .scrollBar(BarState.Off)
      .clip(false)
      .backgroundColor($r('app.color.hm_page_transparent'))
    }
  }
}
