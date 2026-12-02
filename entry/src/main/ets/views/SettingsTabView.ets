import { SettingsImageCacheSection } from './SettingsImageCacheSection';
import { AppTextStyle, AppTextRole } from '../common/styles/AppVisualStyles';
/* 设置首页：常用选项与二级设置入口。 */
import { common } from '@kit.AbilityKit';
import { appSettings } from '../model/AppSettings';
import { THEME_OPTIONS, LANGUAGE_OPTIONS, VIDEO_PLAYBACK_RATE_OPTIONS } from '../model/SettingsOptions';
import { settingsViewModel } from '../viewmodel/SettingsViewModel';
import { ResponsiveContent } from './ResponsiveContent';
import { scrollers } from '../service/ScrollerRegistry';
import { safeArea } from '../service/SafeAreaController';
import { AppIcon } from './AppIcon';
import { RouterConstants } from '../common/constants/RouterConstants';
import { CommonConstants } from '../common/constants/CommonConstants';
import { ThemeColorController } from '../service/ThemeColorController';
import { SettingsOptionRow } from './SettingsOptionRow';

@ComponentV2
export struct SettingsTabView {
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

  @Builder
  Leading(icon: Resource, title: ResourceStr) {
    Row({ space: $r('app.float.space_12') }) {
      AppIcon({ source: icon, iconSize: $r('app.float.icon_primary_size'), tint: ThemeColorController.brand() })
      Text(title)
        .attributeModifier(new AppTextStyle(AppTextRole.BODY))
        .fontColor($r('app.color.hm_text_primary'))
        .layoutWeight(1)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }.layoutWeight(1)
  }

  @Builder
  LinkRow(icon: Resource, title: ResourceStr, route: string) {
    Row({ space: $r('app.float.icon_text_gap') }) {
      this.Leading(icon, title)

      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize($r('app.float.icon_disclosure_size'))
        .fontColor([$r('app.color.hm_text_secondary')])
    }
    .width('100%')
    .constraintSize({ minHeight: $r('app.float.row_single_min_height') })
    .padding({ left: $r('app.float.list_card_padding'), right: $r('app.float.list_card_padding'),
      top: $r('app.float.space_12'), bottom: $r('app.float.space_12') })
    .onClick(() => this.navPathStack.pushPath(new NavPathInfo(route, '')))
  }

  build() {
    ResponsiveContent() {
      Scroll(scrollers.settings) {
        Column() {
          Column() {
            Row().height(safeArea.contentTopInsetVp)
            this.SectionTitle($r('app.string.section_common_settings'))
            Column() {
              SettingsOptionRow({
                icon: $r('app.media.icon_moon'),
                title: $r('app.string.row_theme'),
                choice: THEME_OPTIONS,
                currentId: appSettings.themeMode,
                onPick: (id: string) => settingsViewModel.setTheme(this.hostContext(), id)
              })
              Divider().color($r('app.color.hm_divider'))
              SettingsOptionRow({
                icon: $r('app.media.icon_globe'),
                title: $r('app.string.row_language'),
                choice: LANGUAGE_OPTIONS,
                currentId: appSettings.languageMode,
                onPick: (id: string) => settingsViewModel.setLanguage(id)
              })
              Divider().color($r('app.color.hm_divider'))
              SettingsOptionRow({
                icon: $r('app.media.icon_play'),
                title: $r('app.string.row_video_playback_rate'),
                choice: VIDEO_PLAYBACK_RATE_OPTIONS,
                currentId: appSettings.videoPlaybackRate,
                onPick: (id: string) => settingsViewModel.setVideoPlaybackRate(id)
              })
            }
            .width('100%')
            .backgroundColor($r('app.color.hm_card_background'))
            .borderRadius($r('app.float.radius_content_card'))

            this.SectionTitle($r('app.string.image_cache_section'))
            SettingsImageCacheSection()

            this.SectionTitle($r('app.string.section_more_settings'))
            Column() {
              this.LinkRow($r('app.media.icon_sun'), $r('app.string.settings_appearance_title'),
                RouterConstants.PAGE_SETTINGS_APPEARANCE)
              Divider().color($r('app.color.hm_divider'))
              this.LinkRow($r('app.media.icon_eye_closed'), $r('app.string.settings_privacy_title'),
                RouterConstants.PAGE_SETTINGS_PRIVACY)
            }
            .width('100%')
            .backgroundColor($r('app.color.hm_card_background'))
            .borderRadius($r('app.float.radius_content_card'))
            Blank().height(safeArea.contentBottomInsetVp)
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
      .align(Alignment.TopStart)
      .scrollBar(BarState.Off)
      .clip(false)
      .backgroundColor($r('app.color.hm_page_transparent'))
    }
  }
}
