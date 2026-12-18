import { AppIconName } from '../constants/AppIconName';
import { AppIconButton } from './AppIconButton';

/** 兼容现有悬浮入口；玻璃样式与普通图标按钮共用交互实现。 */
@ComponentV2
export struct GlassIconButton {
  @Param icon: AppIconName = AppIconName.REFRESH;
  @Param label: Resource = $r('app.string.action_refresh');
  @Param disabled: boolean = false;
  @Param danger: boolean = false;
  @Param controlId: string = '';
  @Event onTap: () => void = (): void => {};

  build() {
    AppIconButton({ icon: this.icon, label: this.label, disabled: this.disabled,
      danger: this.danger, controlId: this.controlId, glass: true,
      onTap: (): void => this.onTap() })
  }
}
