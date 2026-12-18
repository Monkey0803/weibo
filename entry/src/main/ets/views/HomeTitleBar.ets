import { AdaptiveLayoutMetrics } from '../service/AdaptiveLayoutMetrics';
import { AppMenu } from '../common/components/AppMenu';
import { MenuItemSpec, MenuSpec } from '../common/components/MenuSpec';
import { MaterialController } from '../service/MaterialController';
import { AppTypographyMetrics, appTypographyMetrics } from '../common/styles/AppTypographyMetrics';
import { AppIconName } from '../common/constants/AppIconName';
import { AppIcon } from '../common/components/AppIcon';
import { AppUnreadBadge } from '../common/components/AppUnreadBadge';
import { SegmentButtonV2Items } from '@kit.ArkUI';
import { AppSettings, appSettings } from '../model/AppSettings';
import { FeedKind } from '../model/WeiboModels';
import { authViewModel } from '../viewmodel/AuthViewModel';
import { scrollers } from '../service/ScrollerRegistry';
import { RouterConstants } from '../common/constants/RouterConstants';
import { AppSegmentButton } from '../common/components/AppSegmentButton';
import { feedViewModel } from '../viewmodel/FeedViewModel';
import { notificationCenterViewModel } from '../viewmodel/NotificationCenterViewModel';
import { WeiboButtonSystemMaterialModifier } from '../common/modifiers/SystemMaterialModifiers';

@ComponentV2
export struct HomeTitleBar {
  @Require @Param navPathStack: NavPathStack;
  @Local compact: boolean = false;
  @Local useMenu: boolean = false;
  @Local settings: AppSettings = appSettings;
  @Local typography: AppTypographyMetrics = appTypographyMetrics;

  @Monitor('settings.languageMode', 'typography.fontScale')
  onTypographyChange(): void {
    this.updateLayout();
  }

  private availableWidth: number = 0;
  private feedSegments: SegmentButtonV2Items = new SegmentButtonV2Items([
    { text: $r('app.string.feed_following') },
    { text: $r('app.string.feed_hot') }
  ]);

  private refreshHomeFeed(): void {
    const kind: FeedKind = feedViewModel.kind;
    feedViewModel.rememberScrollOffset(kind, 0);
    scrollers.homeFor(kind).scrollTo({ xOffset: 0, yOffset: 0, animation: false });
    feedViewModel.refresh(kind);
  }

  private openHotSearch(): void {
    this.navPathStack.pushPath(new NavPathInfo(RouterConstants.PAGE_HOT_SEARCH, ''));
  }

  private openCompose(): void {
    const page = authViewModel.loggedIn ? RouterConstants.PAGE_COMPOSE : RouterConstants.PAGE_LOGIN;
    this.navPathStack.pushPath(new NavPathInfo(page, ''));
  }

  private actions(): MenuSpec {
    return MenuSpec.fromItems([
      new MenuItemSpec('hot', $r('app.string.hot_search_title'), (): void => this.openHotSearch()).withIcon(AppIconName.HOT),
      new MenuItemSpec('compose', $r('app.string.compose_title'), (): void => this.openCompose()).withIcon(AppIconName.COMPOSE),
      new MenuItemSpec('refresh', $r('app.string.action_refresh'), (): void => this.refreshHomeFeed()).withIcon(AppIconName.REFRESH)
    ]);
  }

  @Builder
  actionMenu() {
    AppMenu(this.actions())
  }

  private updateLayout(): void {
    const ui = this.getUIContext();
    const context = ui.getHostContext();
    if (context === undefined || this.availableWidth <= 0) { return; }
    try {
      const target: number = ui.px2vp(context.resourceManager.getNumber($r('app.float.icon_button_size').id));
      const gap: number = ui.px2vp(context.resourceManager.getNumber($r('app.float.space_8').id));
      this.compact = this.availableWidth < 9 * target;
      const measure = ui.getMeasureUtils();
      const label: number = ui.px2vp(Math.max(
        measure.measureText({ textContent: $r('app.string.feed_following'),
          fontSize: $r('app.float.type_secondary_size'), fontWeight: FontWeight.Medium }),
        measure.measureText({ textContent: $r('app.string.feed_hot'),
          fontSize: $r('app.float.type_secondary_size'), fontWeight: FontWeight.Medium })));
      const margins: number = this.compact ? gap : 7 * gap;
      this.useMenu = AdaptiveLayoutMetrics.needsHomeMenu(this.availableWidth - margins, target, label, gap);
    } catch (_error) {
      this.useMenu = true;
    }
  }

  build() {
    Row({ space: this.compact ? 0 : $r('app.float.space_8') }) {
      Column() {
        AppSegmentButton({
          items: this.feedSegments,
          selectedIndex: feedViewModel.kind,
          config: {
            immersive: appSettings.immersiveOn,
            inMaterialScope: true,
            maxFontScale: this.compact ? 1.2 : undefined
          },
          onSelectedIndexChange: (index: number) => {
            feedViewModel.select(index === 0 ? FeedKind.FOLLOWING : FeedKind.HOT);
          }
        })
      }
      .layoutWeight(1)
      .constraintSize({ minWidth: 0 })
      if (!this.useMenu) {
        Button({ type: ButtonType.Circle }) {
          AppIcon({ icon: AppIconName.HOT, iconSize: $r('app.float.icon_disclosure_size'), tint: $r('sys.color.font_primary') })
        }
        .buttonStyle(ButtonStyleMode.TEXTUAL)
        .width($r('app.float.icon_button_size')).height($r('app.float.icon_button_size'))
        .flexShrink(0)
        .padding(0)
        .backgroundColor(appSettings.immersiveOn ? $r('app.color.hm_action_glass_fill') : Color.Transparent)
        .backdropBlur(appSettings.immersiveOn ? BlurStyle.COMPONENT_THICK : BlurStyle.NONE)
        .attributeModifier(new WeiboButtonSystemMaterialModifier(appSettings.immersiveOn, true))
        .accessibilityText($r('app.string.hot_search_title'))
        .onClick(() => this.openHotSearch())
        .constraintSize({ minHeight: $r('app.float.control_min_height') })
        Button({ type: ButtonType.Circle }) {
          AppIcon({ icon: AppIconName.COMPOSE, iconSize: $r('app.float.icon_disclosure_size'), tint: $r('sys.color.font_primary') })
        }
        .buttonStyle(ButtonStyleMode.TEXTUAL)
        .width($r('app.float.icon_button_size')).height($r('app.float.icon_button_size'))
        .flexShrink(0)
        .padding(0)
        .backgroundColor(appSettings.immersiveOn ? $r('app.color.hm_action_glass_fill') : Color.Transparent)
        .backdropBlur(appSettings.immersiveOn ? BlurStyle.COMPONENT_THICK : BlurStyle.NONE)
        .attributeModifier(new WeiboButtonSystemMaterialModifier(appSettings.immersiveOn, true))
        .accessibilityText($r('app.string.compose_title'))
        .onClick(() => this.openCompose())
        .constraintSize({ minHeight: $r('app.float.control_min_height') })
      }
      Button({ type: ButtonType.Circle }) {
        Stack({ alignContent: Alignment.TopEnd }) {
          AppIcon({ icon: AppIconName.BELL, iconSize: $r('app.float.icon_disclosure_size'), tint: $r('sys.color.font_primary') })
          if (notificationCenterViewModel.unreadAvailable && notificationCenterViewModel.counts.total() > 0) {
            AppUnreadBadge({ count: notificationCenterViewModel.counts.total(), compact: true,
              tint: $r('app.color.hm_error') })
              .offset({ x: $r('app.float.notification_badge_offset'), y: $r('app.float.notification_badge_offset_top') })
          }
        }
      }
      .buttonStyle(ButtonStyleMode.TEXTUAL)
      .width($r('app.float.icon_button_size')).height($r('app.float.icon_button_size'))
      .flexShrink(0)
      .padding(0)
      .backgroundColor(appSettings.immersiveOn ? $r('app.color.hm_action_glass_fill') : Color.Transparent)
      .backdropBlur(appSettings.immersiveOn ? BlurStyle.COMPONENT_THICK : BlurStyle.NONE)
      .attributeModifier(new WeiboButtonSystemMaterialModifier(appSettings.immersiveOn, true))
      .accessibilityText($r('app.string.notification_title'))
      .onClick(() => {
        if (authViewModel.loggedIn) {
          this.navPathStack.pushPath(new NavPathInfo(RouterConstants.PAGE_NOTIFICATIONS, ''));
        } else {
          this.navPathStack.pushPath(new NavPathInfo(RouterConstants.PAGE_LOGIN, ''));
        }
      })
      .constraintSize({ minHeight: $r('app.float.control_min_height') })
      if (this.useMenu) {
        Button({ type: ButtonType.Circle }) {
          AppIcon({
            icon: AppIconName.MORE,
            iconSize: $r('app.float.icon_disclosure_size'),
            tint: $r('sys.color.font_primary')
          })
        }
        .buttonStyle(ButtonStyleMode.TEXTUAL)
        .width($r('app.float.icon_button_size')).height($r('app.float.icon_button_size'))
        .flexShrink(0)
        .padding(0)
        .backgroundColor(appSettings.immersiveOn ? $r('app.color.hm_action_glass_fill') : Color.Transparent)
        .backdropBlur(appSettings.immersiveOn ? BlurStyle.COMPONENT_THICK : BlurStyle.NONE)
        .attributeModifier(new WeiboButtonSystemMaterialModifier(appSettings.immersiveOn, true))
        .accessibilityText($r('app.string.action_more'))
        .id('home_actions')
        .bindMenu(this.actionMenu(), MaterialController.menuOptions(appSettings.immersiveOn))
        .constraintSize({ minHeight: $r('app.float.control_min_height') })
      } else {
        Button({ type: ButtonType.Circle }) {
          AppIcon({
            icon: AppIconName.REFRESH,
            iconSize: $r('app.float.icon_disclosure_size'),
            tint: $r('sys.color.font_primary')
          })
        }
        .buttonStyle(ButtonStyleMode.TEXTUAL)
        .width($r('app.float.icon_button_size')).height($r('app.float.icon_button_size'))
        .flexShrink(0)
        .padding(0)
        .backgroundColor(appSettings.immersiveOn ? $r('app.color.hm_action_glass_fill') : Color.Transparent)
        .backdropBlur(appSettings.immersiveOn ? BlurStyle.COMPONENT_THICK : BlurStyle.NONE)
        .attributeModifier(new WeiboButtonSystemMaterialModifier(appSettings.immersiveOn, true))
        .accessibilityText($r('app.string.action_refresh'))
        .id('home_refresh')
        .onClick(() => this.refreshHomeFeed())
        .constraintSize({ minHeight: $r('app.float.control_min_height') })
      }
    }
    .width('100%')
    .padding({
      left: this.compact ? $r('app.float.space_4') : $r('app.float.space_16'),
      right: this.compact ? $r('app.float.space_4') : $r('app.float.space_8')
    })
    .onAreaChange((_old: Area, area: Area): void => {
      this.availableWidth = Number(area.width);
      this.updateLayout();
    })
  }
}
