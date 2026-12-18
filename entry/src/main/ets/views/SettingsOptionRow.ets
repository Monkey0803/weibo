import { appTypographyMetrics } from '../common/styles/AppTypographyMetrics';
import { AppIconName } from '../common/constants/AppIconName';
import { AppIcon } from '../common/components/AppIcon';
import { AppTextStyle, AppTextRole } from '../common/styles/AppVisualStyles';
import { ChoiceSet, THEME_OPTIONS } from '../model/SettingsOptions';
import { appSettings } from '../model/AppSettings';
import { MaterialController } from '../service/MaterialController';
import { ThemeColorController } from '../service/ThemeColorController';
import { AppMenu } from '../common/components/AppMenu';
import { choiceMenu } from '../common/components/ChoiceMenu';

function settingsChoiceMenuOptions(immersiveOn: boolean): MenuOptions {
  const options: MenuOptions = MaterialController.menuOptions(immersiveOn);
  options.placement = Placement.BottomRight;
  return options;
}

/** 设置页通用的响应式单选行。 */
@ComponentV2
export struct SettingsOptionRow {
  @Param icon: AppIconName = AppIconName.RINGS;
  @Param title: ResourceStr = '';
  @Param choice: ChoiceSet = THEME_OPTIONS;
  @Param currentId: string = '';
  @Event onPick: (id: string) => void = (_id: string): void => {};

  build() {
    Row({ space: $r('app.float.icon_text_gap') }) {
      AppIcon({
        icon: this.icon,
        iconSize: $r('app.float.icon_primary_size'),
        tint: ThemeColorController.brand()
      })
      if (appTypographyMetrics.fontScale > 1) {
        Column({ space: $r('app.float.space_4') }) {
          Text(this.title).attributeModifier(new AppTextStyle(AppTextRole.BODY))
            .fontColor($r('app.color.hm_text_primary'))
          Text(this.choice.labelOf(this.currentId)).attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
            .fontColor($r('app.color.hm_text_secondary'))
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      } else {
        Text(this.title).attributeModifier(new AppTextStyle(AppTextRole.BODY))
          .fontColor($r('app.color.hm_text_primary')).layoutWeight(1)
        Text(this.choice.labelOf(this.currentId)).attributeModifier(new AppTextStyle(AppTextRole.BODY))
          .fontColor($r('app.color.hm_text_secondary')).constraintSize({ maxWidth: '40%' })
      }
      AppIcon({
        icon: AppIconName.DOWN,
        iconSize: $r('app.float.icon_disclosure_size'),
        tint: $r('app.color.hm_text_secondary')
      })
    }
    .width('100%')
    .constraintSize({ minHeight: $r('app.float.row_single_min_height') })
    .padding({ left: $r('app.float.list_card_padding'), right: $r('app.float.list_card_padding'),
      top: $r('app.float.space_12'), bottom: $r('app.float.space_12') })
    .bindMenu(AppMenu(choiceMenu(this.choice, this.currentId, this.onPick)),
      settingsChoiceMenuOptions(appSettings.immersiveOn))
  }
}
