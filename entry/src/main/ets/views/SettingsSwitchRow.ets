import { AppIcon } from '../common/components/AppIcon';
import { AppIconName } from '../common/constants/AppIconName';
import { AppTextStyle, AppTextRole } from '../common/styles/AppVisualStyles';
import { ThemeColorController } from '../service/ThemeColorController';

/** The native switch exposes its state. Announce the visible title once on that control. */
@ComponentV2
export struct SettingsSwitchRow {
  @Param icon: AppIconName | undefined = undefined;
  @Require @Param title: Resource;
  @Param isOn: boolean = false;
  @Event onToggle: (value: boolean) => void = () => {};

  build() {
    Row({ space: $r('app.float.icon_text_gap') }) {
      Row({ space: $r('app.float.space_12') }) {
        if (this.icon !== undefined) {
          AppIcon({ icon: this.icon, iconSize: $r('app.float.icon_primary_size'), tint: ThemeColorController.brand() })
        }
        Text(this.title).attributeModifier(new AppTextStyle(AppTextRole.BODY))
          .fontColor($r('app.color.hm_text_primary')).layoutWeight(1)
      }.layoutWeight(1).accessibilityLevel('no-hide-descendants')
      Toggle({ type: ToggleType.Switch, isOn: this.isOn })
        .selectedColor(ThemeColorController.brand())
        .accessibilityText(this.title)
        .onChange((value: boolean): void => this.onToggle(value))
    }
    .width('100%')
    .constraintSize({ minHeight: $r('app.float.row_single_min_height') })
    .padding({ left: $r('app.float.list_card_padding'), right: $r('app.float.list_card_padding'),
      top: $r('app.float.space_12'), bottom: $r('app.float.space_12') })
  }
}
