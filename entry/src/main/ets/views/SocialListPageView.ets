import { AppTextStyle, AppTextRole } from '../common/styles/AppVisualStyles';
import { LoadState, SocialListRouteParam, UserRouteParam,
  WeiboUser } from '../model/WeiboModels';
import { RouterConstants } from '../common/constants/RouterConstants';
import { SocialListViewModel } from '../viewmodel/SocialListViewModel';
import { scrollers } from '../service/ScrollerRegistry';
import { safeArea } from '../service/SafeAreaController';
import { CommonConstants } from '../common/constants/CommonConstants';
import { SocialRichText } from '../common/components/SocialRichText';
import { ThemeColorController } from '../service/ThemeColorController';
import { socialEntityInteractionGuard } from '../service/SocialEntityInteractionGuard';

@ComponentV2
export struct SocialListPageView {
  @Param navPathStack: NavPathStack = new NavPathStack();
  @Param routeParam: SocialListRouteParam = new SocialListRouteParam('', 0, '');
  private viewModel: SocialListViewModel = new SocialListViewModel();
  @Local viewportHeightVp: number = 0;

  aboutToAppear(): void {
    this.viewModel.load(this.routeParam.userId, this.routeParam.kind);
  }

  private openUser(user: WeiboUser): void {
    if (socialEntityInteractionGuard.blocked()) {
      return;
    }
    this.navPathStack.pushPath(new NavPathInfo(RouterConstants.PAGE_PROFILE,
      new UserRouteParam(user.id, user.name)));
  }

  build() {
    List({ scroller: scrollers.socialList }) {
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
      } else if (this.viewModel.state === LoadState.EMPTY) {
        ListItem() { Text($r('app.string.empty_social_list')).attributeModifier(new AppTextStyle(AppTextRole.BODY)).width('100%').textAlign(TextAlign.Center) }
      } else if (this.viewModel.state === LoadState.ERROR) {
        ListItem() {
          Button($r('app.string.action_retry')).fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
            .type(ButtonType.Normal).borderRadius($r('app.float.radius_control'))
            .padding({ left: $r('app.float.space_16'), right: $r('app.float.space_16'),
              top: $r('app.float.space_8'), bottom: $r('app.float.space_8') }).buttonStyle(ButtonStyleMode.TEXTUAL)
            .width('100%').onClick(() => this.viewModel.load(this.routeParam.userId, this.routeParam.kind))
          .constraintSize({ minHeight: $r('app.float.control_min_height') })
        }
      }
      ForEach(this.viewModel.users, (user: WeiboUser) => {
        ListItem() {
          Row({ space: $r('app.float.space_12') }) {
            Image(user.avatarUrl).width($r('app.float.avatar_list_size')).height($r('app.float.avatar_list_size'))
              .borderRadius('50%').objectFit(ImageFit.Cover)
            Column({ space: $r('app.float.space_4') }) {
              Text(user.name).width('100%').maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).attributeModifier(new AppTextStyle(AppTextRole.BODY)).fontWeight(FontWeight.Medium).fontColor($r('app.color.hm_text_primary'))
              if (user.description.length > 0) {
                SocialRichText({
                  text: user.description,
                  entities: user.descriptionEntities,
                  fontSize: $r('app.float.type_secondary_size'),
          lineHeight: $r('app.float.type_secondary_line_height'),
                  fontColor: $r('app.color.hm_text_secondary'),
                  maxLines: 1,
                  brandColor: ThemeColorController.brand(),
                  navPathStack: this.navPathStack,
                  onPlainTap: () => this.openUser(user)
                })
              }
            }.layoutWeight(1).alignItems(HorizontalAlign.Start)
          }.width('100%').padding($r('app.float.list_card_padding')).constraintSize({ minHeight: $r('app.float.row_social_min_height') })
            .backgroundColor($r('app.color.hm_card_glass'))
            .borderRadius($r('app.float.radius_list_card'))
            .margin({ bottom: $r('app.float.list_card_gap') }).onClick(() => this.openUser(user))
        }
      }, (user: WeiboUser) => user.id)
      if (this.viewModel.users.length === 0) {
        ListItem() { Row().height(CommonConstants.shortContentScrollDistance(this.viewportHeightVp)) }
      }
      if (this.viewModel.hasMore) {
        ListItem() { Button($r('app.string.action_load_more')).fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
                       .type(ButtonType.Normal).borderRadius($r('app.float.radius_control'))
                       .padding({ left: $r('app.float.space_16'), right: $r('app.float.space_16'),
                         top: $r('app.float.space_8'), bottom: $r('app.float.space_8') }).buttonStyle(ButtonStyleMode.TEXTUAL)
          .width('100%').onClick(() => this.viewModel.loadMore())
                     .constraintSize({ minHeight: $r('app.float.control_min_height') }) }
      }
    }.width('100%').height('100%').padding({ left: $r('app.float.page_gutter'), right: $r('app.float.page_gutter') })
      .contentEndOffset(this.viewModel.users.length <= 1 ? this.viewportHeightVp : 0)
      .onAreaChange((_oldArea: Area, newArea: Area) => this.viewportHeightVp = Number(newArea.height))
      .scrollBar(BarState.Off)
  }
}
