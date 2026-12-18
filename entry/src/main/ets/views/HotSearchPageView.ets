import { AppIconName } from '../common/constants/AppIconName';
import { AppIconButton } from '../common/components/AppIconButton';
import { AppTextStyle, AppTextRole } from '../common/styles/AppVisualStyles';
import { EntitySearchRouteParam, LoadState, WeiboHotTopic } from '../model/WeiboModels';
import { HotSearchViewModel } from '../viewmodel/HotSearchViewModel';
import { scrollers } from '../service/ScrollerRegistry';
import { safeArea } from '../service/SafeAreaController';
import { CommonConstants } from '../common/constants/CommonConstants';
import { appSettings } from '../model/AppSettings';
import { SocialCountFormatter } from '../service/SocialCountFormatter';
import { HotSearchPresentation, HotSearchRankKind } from '../service/HotSearchPresentation';
import { RouterConstants } from '../common/constants/RouterConstants';
import { ResponsiveContent } from './ResponsiveContent';

@ComponentV2
export struct HotSearchPageView {
  @Param navPathStack: NavPathStack = new NavPathStack();
  private viewModel: HotSearchViewModel = new HotSearchViewModel();
  @Local viewportHeightVp: number = 0;

  aboutToAppear(): void {
    this.viewModel.load();
  }

  private openTopic(topic: WeiboHotTopic): void {
    this.navPathStack.pushPath(new NavPathInfo(RouterConstants.PAGE_ENTITY_SEARCH,
      EntitySearchRouteParam.forTopic(topic.word)));
  }

  private rankText(topic: WeiboHotTopic): ResourceStr {
    const kind: HotSearchRankKind = HotSearchPresentation.rankKind(topic);
    if (kind === HotSearchRankKind.COMMERCIAL) {
      return $r('app.string.hot_search_commercial');
    }
    if (kind === HotSearchRankKind.PINNED) {
      return $r('app.string.hot_search_pinned');
    }
    return topic.rank.toString();
  }

  private rankColor(topic: WeiboHotTopic): ResourceColor {
    const kind: HotSearchRankKind = HotSearchPresentation.rankKind(topic);
    if (kind === HotSearchRankKind.FIRST) {
      return $r('app.color.hm_hot_search_first');
    }
    if (kind === HotSearchRankKind.SECOND) {
      return $r('app.color.hm_hot_search_second');
    }
    if (kind === HotSearchRankKind.THIRD) {
      return $r('app.color.hm_hot_search_third');
    }
    return $r('app.color.hm_text_secondary');
  }

  private badgeColor(label: string): ResourceColor {
    if (label === '新') {
      return $r('app.color.hm_hot_search_new');
    }
    if (label === '沸' || label === '爆') {
      return $r('app.color.hm_hot_search_first');
    }
    if (label === '热') {
      return $r('app.color.hm_hot_search_second');
    }
    return $r('app.color.hm_text_secondary');
  }

  private badgeBackground(label: string): ResourceColor {
    if (label === '新') {
      return $r('app.color.hm_hot_search_new_soft');
    }
    if (label === '沸' || label === '爆') {
      return $r('app.color.hm_hot_search_hot_soft');
    }
    if (label === '热') {
      return $r('app.color.hm_hot_search_warm_soft');
    }
    return $r('app.color.hm_media_placeholder');
  }

  build() {
    ResponsiveContent() {
      List({ scroller: scrollers.hotSearch }) {
        ListItem() { Row().height(safeArea.contentTopInsetVp) }
          .margin({ bottom: $r('app.float.space_12') })
        ListItemGroup() {
          if (this.viewModel.state === LoadState.LOADING) {
            ListItem() {
              Row() {
                LoadingProgress()
                  .width($r('app.float.progress_size'))
                  .height($r('app.float.progress_size'))
              }.width('100%').justifyContent(FlexAlign.Center).padding($r('app.float.space_20'))
            }
          } else if (this.viewModel.state === LoadState.ERROR) {
            ListItem() {
              Column({ space: $r('app.float.space_12') }) {
                Text(this.viewModel.errorMessage.length > 0 ? this.viewModel.errorMessage :
                  $r('app.string.error_api_unavailable')).attributeModifier(new AppTextStyle(AppTextRole.BODY)).fontColor($r('app.color.hm_error'))
                AppIconButton({ icon: AppIconName.REFRESH, label: $r('app.string.action_retry'),
                  onTap: (): void => { this.viewModel.load(); } })
              }.width('100%').padding($r('app.float.space_20'))
            }
          } else if (this.viewModel.state === LoadState.EMPTY) {
            ListItem() {
              Text($r('app.string.empty_hot_search')).attributeModifier(new AppTextStyle(AppTextRole.BODY))
                .fontColor($r('app.color.hm_text_secondary'))
                .width('100%').textAlign(TextAlign.Center).padding($r('app.float.space_20'))
            }
          }
          ForEach(this.viewModel.topics, (topic: WeiboHotTopic) => {
            ListItem() {
              Button({ type: ButtonType.Normal, stateEffect: true }) {
                Row({ space: $r('app.float.space_12') }) {
                  Text(this.rankText(topic))
                    .fontSize(HotSearchPresentation.rankKind(topic) === HotSearchRankKind.PINNED ||
                      HotSearchPresentation.rankKind(topic) === HotSearchRankKind.COMMERCIAL ?
                      $r('app.float.type_metadata_size') : $r('app.float.type_body_size'))
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.rankColor(topic))
                    .textAlign(TextAlign.Center)
                    .width($r('app.float.hot_search_rank_width'))
                    .flexShrink(0)
                  Column({ space: $r('app.float.space_4') }) {
                    Text(topic.word)
                      .attributeModifier(new AppTextStyle(AppTextRole.BODY))
                      .fontColor($r('app.color.hm_text_primary'))
                      .fontWeight(FontWeight.Medium)
                      .maxLines(2)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .width('100%').textAlign(TextAlign.Start)
                    if (topic.heat > 0) {
                      Text($r('app.string.hot_search_heat',
                        SocialCountFormatter.format(topic.heat, appSettings.languageMode)))
                        .attributeModifier(new AppTextStyle(AppTextRole.METADATA))
                        .fontColor($r('app.color.hm_text_secondary'))
                    }
                  }.layoutWeight(1).alignItems(HorizontalAlign.Start)
                  if (topic.label.length > 0) {
                    Text(topic.label)
                      .attributeModifier(new AppTextStyle(AppTextRole.METADATA))
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.badgeColor(topic.label))
                      .backgroundColor(this.badgeBackground(topic.label))
                      .padding({ left: $r('app.float.space_4'), right: $r('app.float.space_4'),
                        top: $r('app.float.label_gap'), bottom: $r('app.float.label_gap') })
                      .borderRadius($r('app.float.space_4'))
                      .constraintSize({ maxWidth: $r('app.float.hot_search_badge_max_width') })
                      .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                      .flexShrink(0)
                  }
                }
                .width('100%')
                .constraintSize({ minHeight: $r('app.float.hot_search_row_min_height') })
                .padding({ left: $r('app.float.space_12'), right: $r('app.float.space_12'),
                  top: $r('app.float.space_12'), bottom: $r('app.float.space_12') })
              }
              .width('100%').padding(0)
              .backgroundColor(Color.Transparent)
              .onClick(() => this.openTopic(topic))
            }
          }, (topic: WeiboHotTopic) => topic.word)
        }
        .backgroundColor($r('app.color.hm_card_glass'))
        .borderRadius($r('app.float.radius_content_card'))
        .clip(true)
        .divider({ strokeWidth: $r('app.float.hot_search_divider_width'), color: $r('app.color.hm_divider'),
          startMargin: $r('app.float.hot_search_divider_inset'), endMargin: $r('app.float.space_12') })
        if (this.viewModel.topics.length === 0) {
          ListItem() { Row().height(CommonConstants.shortContentScrollDistance(this.viewportHeightVp)) }
        }
        ListItem() { Row().height(safeArea.bottomInsetVp).margin({ top: $r('app.float.space_16') }) }
      }
      .width('100%').height('100%')
      .padding({ left: $r('app.float.page_gutter'), right: $r('app.float.page_gutter') })
      .contentEndOffset(this.viewModel.topics.length <= 1 ? this.viewportHeightVp : 0)
      .onAreaChange((_oldArea: Area, newArea: Area) => this.viewportHeightVp = Number(newArea.height))
      .scrollBar(BarState.Off)
    }
  }
}
