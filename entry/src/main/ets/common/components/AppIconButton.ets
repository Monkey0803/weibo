import { AppIconName } from '../constants/AppIconName';
import { AppIcon } from './AppIcon';
import { ThemeColorController } from '../../service/ThemeColorController';

/** 媒体图形阴影只模糊字形，不投影按钮容器。 */
export interface AppIconShadowOptions {
  radius: Resource;
  color: ResourceColor;
  offsetX: Length;
  offsetY: Length;
}

/** 普通及悬浮图标按钮共用点击、禁用和无障碍行为。 */
@ComponentV2
export struct AppIconButton {
  @Param icon: AppIconName = AppIconName.REFRESH;
  @Param label: Resource = $r('app.string.action_refresh');
  @Param disabled: boolean = false;
  @Param loading: boolean = false;
  @Param danger: boolean = false;
  @Param glass: boolean = false;
  // Ordinary buttons may opt into a backplate; glass keeps its own material recipe.
  @Param surfaceColor: ResourceColor = Color.Transparent;
  // Optional compact backplate; the native button keeps its full 44vp hit area.
  @Param surfaceSize: Resource | undefined = undefined;
  @Param surfaceAlignment: Alignment = Alignment.Center;
  @Param tint: ResourceColor | undefined = undefined;
  @Param iconShadow: AppIconShadowOptions | undefined = undefined;
  @Param controlId: string = '';
  @Event onTap: () => void = (): void => {};

  private glyphColor(): ResourceColor {
    return this.danger ? $r('app.color.hm_error') : (this.tint ?? ThemeColorController.brand());
  }

  private iconShadowBlurRadius(): number {
    const shadow: AppIconShadowOptions | undefined = this.iconShadow;
    const context = this.getUIContext().getHostContext();
    if (shadow === undefined || context === undefined) { return 0; }
    try { return this.getUIContext().px2vp(context.resourceManager.getNumber(shadow.radius.id)); } catch (error) { return 0; }
  }

  build() {
    // 外层仍参与命中测试，避免原生禁用按钮把触摸交给卡片/预览父节点。
    Stack() {
      Button({ type: ButtonType.Normal, stateEffect: !this.disabled && !this.loading,
        buttonStyle: this.glass ? ButtonStyleMode.NORMAL : ButtonStyleMode.TEXTUAL }) {
        Stack({ alignContent: !this.glass && this.surfaceSize !== undefined ? this.surfaceAlignment : Alignment.Center }) {
          Stack() {
            if (this.loading) {
              LoadingProgress()
                .width($r('app.float.icon_primary_size'))
                .height($r('app.float.icon_primary_size'))
                .color(this.glyphColor())
                .accessibilityLevel('no-hide-descendants')
            } else if (this.iconShadow !== undefined) {
              Stack() {
                AppIcon({ icon: this.icon, iconSize: $r('app.float.icon_primary_size'), tint: this.iconShadow.color })
                  .blur(this.iconShadowBlurRadius())
                  .offset({ x: this.iconShadow.offsetX, y: this.iconShadow.offsetY })
                  .accessibilityLevel('no-hide-descendants')
                AppIcon({ icon: this.icon, iconSize: $r('app.float.icon_primary_size'), tint: this.glyphColor() })
              }
            } else {
              AppIcon({ icon: this.icon, iconSize: $r('app.float.icon_primary_size'), tint: this.glyphColor() })
            }
          }
          .width(!this.glass && this.surfaceSize !== undefined ? this.surfaceSize : '100%')
          .height(!this.glass && this.surfaceSize !== undefined ? this.surfaceSize : '100%')
          .backgroundColor(!this.glass && this.surfaceSize !== undefined ? this.surfaceColor : Color.Transparent)
          .borderRadius('50%')
        }.width('100%').height('100%')
      }
      .width('100%')
      .height('100%')
      .padding(0)
      .backgroundColor(this.glass ? $r('app.color.hm_action_glass_fill') :
        (this.surfaceSize !== undefined ? Color.Transparent : this.surfaceColor))
      .backdropBlur(this.glass ? BlurStyle.COMPONENT_THICK : BlurStyle.NONE)
      .border({ width: this.glass ? $r('app.float.action_glass_stroke') : 0,
        color: this.glass ? $r('app.color.hm_action_glass_stroke') : Color.Transparent })
      .borderRadius(this.glass ? $r('app.float.icon_button_radius') : $r('app.float.radius_control'))
      .shadow({ radius: this.glass ? $r('app.float.action_glass_shadow_radius') : 0,
        color: this.glass ? $r('app.color.hm_action_glass_shadow') : Color.Transparent,
        offsetX: 0, offsetY: this.glass ? $r('app.float.action_glass_shadow_offset') : 0 })
      .enabled(!this.disabled && !this.loading)
      .opacity(this.disabled ? 0.5 : 1)
      .accessibilityText(this.label)
      .onClick((): void => {
        if (!this.disabled && !this.loading) { this.onTap(); }
      })
      .id(this.controlId)
    }
    .width($r('app.float.icon_button_size'))
    .height($r('app.float.icon_button_size'))
    .constraintSize({ minHeight: $r('app.float.control_min_height') })
    .accessibilityLevel('no')
    .onTouch((event: TouchEvent): void => { event.stopPropagation(); })
    .onClick((): void => {})
  }
}
