import { AppIconName } from '../constants/AppIconName';
import { AppIcon } from './AppIcon';
import { ThemeColorController } from '../../service/ThemeColorController';

/** 图文按钮的展示内容；原生 Button 继续持有事件、禁用状态和读屏标签。 */
@ComponentV2
export struct AppActionLabel {
  @Param icon: AppIconName = AppIconName.INFO;
  @Param label: ResourceStr = '';
  @Param tint: ResourceColor | undefined = undefined;
  @Param stretch: boolean = false;

  build() {
    Row({ space: $r('app.float.icon_text_gap') }) {
      AppIcon({ icon: this.icon, iconSize: $r('app.float.icon_primary_size'),
        tint: this.tint ?? ThemeColorController.brand() })
        .flexShrink(0)
      Text(this.label)
        .fontSize($r('app.float.type_body_size'))
        .fontColor(this.tint ?? ThemeColorController.brand())
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .flexShrink(1)
        .layoutWeight(this.stretch ? 1 : 0)
    }
    .width(this.stretch ? '100%' : undefined)
    .alignItems(VerticalAlign.Center)
    .justifyContent(FlexAlign.Center)
    .accessibilityLevel('no-hide-descendants')
  }
}
