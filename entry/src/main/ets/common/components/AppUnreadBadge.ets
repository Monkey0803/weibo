import { ThemeColorController } from '../../service/ThemeColorController';

/** 单数字正圆、多数字胶囊；文字不随系统字号放大，读屏保留完整数量。 */
@ComponentV2
export struct AppUnreadBadge {
  @Param count: number = 0;
  @Param compact: boolean = false;
  @Param tint: ResourceColor | undefined = undefined;

  build() {
    if (this.count > 0) {
      Row() {
        Text(this.count > 99 ? '99+' : this.count.toString())
          .fontSize($r('app.float.type_compact_size'))
          .lineHeight($r('app.float.type_compact_line_height'))
          .minFontScale(1)
          .maxFontScale(1)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('sys.color.white'))
          .maxLines(1)
      }
      .width(this.count < 10 ? (this.compact ? $r('app.float.badge_compact_size') :
        $r('app.float.badge_size')) : undefined)
      .height(this.compact ? $r('app.float.badge_compact_size') : $r('app.float.badge_size'))
      .constraintSize({ minWidth: this.compact ? $r('app.float.badge_compact_size') :
        $r('app.float.badge_size') })
      .padding({ left: this.count < 10 ? 0 : (this.compact ? $r('app.float.badge_compact_padding') :
        $r('app.float.badge_padding')), right: this.count < 10 ? 0 : (this.compact ?
        $r('app.float.badge_compact_padding') : $r('app.float.badge_padding')) })
      .alignItems(VerticalAlign.Center)
      .justifyContent(FlexAlign.Center)
      .backgroundColor(this.tint ?? ThemeColorController.brand())
      .borderRadius(this.compact ? $r('app.float.badge_compact_radius') : $r('app.float.badge_radius'))
      .accessibilityGroup(true)
      .accessibilityText($r('app.string.unread_count_accessibility', this.count))
    }
  }
}
