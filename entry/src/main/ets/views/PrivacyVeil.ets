import { AppIconName } from '../common/constants/AppIconName';
import { AppIcon } from '../common/components/AppIcon';
import { AppTextStyle, AppTextRole } from '../common/styles/AppVisualStyles';
/*
 * PrivacyVeil.ets — 防窥遮罩（纯展示）。
 *
 * 盖住除页签栏以外的内容，轻点任意位置把「继续查看」事件交给共享的 AntiPeep 控制器。
 */

import { antiPeep } from '../service/AntiPeep';

@ComponentV2
export struct PrivacyVeil {
  build() {
    Column({ space: $r('app.float.space_16') }) {
      AppIcon({
        icon: AppIconName.EYE_OFF,
        iconSize: $r('app.float.icon_hero_size'),
        tint: $r('app.color.hm_text_primary')
      })
      Text($r('app.string.veil_message'))
        .attributeModifier(new AppTextStyle(AppTextRole.BODY))
        .fontColor($r('app.color.hm_text_primary'))
      Text($r('app.string.veil_dismiss'))
        .attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
        .fontColor($r('app.color.hm_text_secondary'))
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor($r('app.color.hm_veil_background'))
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .hitTestBehavior(HitTestMode.Block)
    .accessibilityGroup(true)
    .accessibilityText($r('app.string.veil_accessible'))
    .onClick(() => {
      antiPeep.acknowledge();
    })
  }
}
