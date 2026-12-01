import { AppTextStyle, AppTextRole } from '../common/styles/AppVisualStyles';
import { EntitySearchRouteParam, LoadState, WeiboHotTopic } from '../model/WeiboModels';
import { HotSearchViewModel } from '../viewmodel/HotSearchViewModel';
import { scrollers } from '../service/ScrollerRegistry';
import { safeArea } from '../service/SafeAreaController';
import { CommonConstants } from '../common/constants/CommonConstants';
import { ThemeColorController } from '../service/ThemeColorController';
import { RouterConstants } from '../common/constants/RouterConstants';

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

  build() {
    List({ scroller: scrollers.hotSearch }) {
      ListItem() { Row().height(safeArea.contentTopInsetVp) }
        .margin({ bottom: $r('app.float.space_16') })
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
            Button($r('app.string.action_retry')).fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
              .type(ButtonType.Normal).borderRadius($r('app.float.radius_control'))
              .padding({ left: $r('app.float.space_16'), right: $r('app.float.space_16'),
                top: $r('app.float.space_8'), bottom: $r('app.float.space_8') }).buttonStyle(ButtonStyleMode.TEXTUAL)
              .onClick(() => this.viewModel.load())
            .constraintSize({ minHeight: $r('app.float.control_min_height') })
          }.width('100%').padding($r('app.float.space_20'))
        }
      } else if (this.viewModel.state === LoadState.EMPTY) {
        ListItem() { Text($r('app.string.empty_hot_search')).attributeModifier(new AppTextStyle(AppTextRole.BODY)).width('100%').textAlign(TextAlign.Center) }
      }
      ForEach(this.viewModel.topics, (topic: WeiboHotTopic) => {
        ListItem() {
          Row({ space: $r('app.float.space_12') }) {
            Text(topic.rank.toString()).attributeModifier(new AppTextStyle(AppTextRole.BODY)).fontColor(topic.rank <= 3 ? ThemeColorController.brand() :
              $r('app.color.hm_text_secondary')).width($r('app.float.control_min_height'))
            Column({ space: $r('app.float.space_4') }) {
              Text(topic.word).attributeModifier(new AppTextStyle(AppTextRole.BODY)).fontColor($r('app.color.hm_text_primary')).fontWeight(FontWeight.Medium)
              if (topic.heat > 0) {
                Text(topic.heat.toString()).attributeModifier(new AppTextStyle(AppTextRole.METADATA))
                  .fontColor($r('app.color.hm_text_secondary'))
              }
            }.layoutWeight(1).alignItems(HorizontalAlign.Start)
            if (topic.label.length > 0) {
              Text(topic.label).attributeModifier(new AppTextStyle(AppTextRole.METADATA)).fontColor(ThemeColorController.brand())
            }
          }.width('100%').padding($r('app.float.space_12')).onClick(() => this.openTopic(topic))
        }
      }, (topic: WeiboHotTopic) => topic.word)
      if (this.viewModel.topics.length === 0) {
        ListItem() { Row().height(CommonConstants.shortContentScrollDistance(this.viewportHeightVp)) }
      }
    }
    .width('100%').height('100%')
    .padding({ left: $r('app.float.page_gutter'), right: $r('app.float.page_gutter') })
    .contentEndOffset(this.viewModel.topics.length <= 1 ? this.viewportHeightVp : 0)
    .onAreaChange((_oldArea: Area, newArea: Area) => this.viewportHeightVp = Number(newArea.height))
    .scrollBar(BarState.Off)
  }
}
