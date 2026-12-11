import { AppIconName } from '../common/constants/AppIconName';
import { AppIconButton } from '../common/components/AppIconButton';
import { SocialUserRow } from './SocialUserRow';
import { AppTextStyle, AppTextRole } from '../common/styles/AppVisualStyles';
import { LoadState, SocialListRouteParam,
  WeiboUser } from '../model/WeiboModels';
import { SocialListViewModel } from '../viewmodel/SocialListViewModel';
import { scrollers } from '../service/ScrollerRegistry';
import { safeArea } from '../service/SafeAreaController';
import { CommonConstants } from '../common/constants/CommonConstants';

@ComponentV2
export struct SocialListPageView {
  @Param navPathStack: NavPathStack = new NavPathStack();
  @Param routeParam: SocialListRouteParam = new SocialListRouteParam('', 0, '');
  private viewModel: SocialListViewModel = new SocialListViewModel();
  @Local viewportHeightVp: number = 0;

  aboutToAppear(): void {
    this.viewModel.load(this.routeParam.userId, this.routeParam.kind);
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
          Row() {
            AppIconButton({ icon: AppIconName.REFRESH, label: $r('app.string.action_retry'),
              onTap: (): void => { this.viewModel.load(this.routeParam.userId, this.routeParam.kind); } })
          }.width('100%').justifyContent(FlexAlign.Center)
        }
      }
      ForEach(this.viewModel.users, (user: WeiboUser) => {
        ListItem() {
          SocialUserRow({ user: user, navPathStack: this.navPathStack })
        }
      }, (user: WeiboUser) => user.id)
      if (this.viewModel.users.length === 0) {
        ListItem() { Row().height(CommonConstants.shortContentScrollDistance(this.viewportHeightVp)) }
      }
      if (this.viewModel.hasMore) {
        ListItem() {
          if (this.viewModel.loadMoreFailed) {
            Row() {
              AppIconButton({ icon: AppIconName.REFRESH, label: $r('app.string.action_retry'),
                onTap: (): void => { this.viewModel.loadMore(); } })
            }.width('100%').justifyContent(FlexAlign.Center)
          } else {
            Button($r('app.string.action_load_more')).fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
                       .type(ButtonType.Normal).borderRadius($r('app.float.radius_control'))
                       .padding({ left: $r('app.float.space_16'), right: $r('app.float.space_16'),
                         top: $r('app.float.space_8'), bottom: $r('app.float.space_8') }).buttonStyle(ButtonStyleMode.TEXTUAL)
          .width('100%').onClick(() => this.viewModel.loadMore())
                     .constraintSize({ minHeight: $r('app.float.control_min_height') })
          }
        }
      }
    }.width('100%').height('100%').padding({ left: $r('app.float.page_gutter'), right: $r('app.float.page_gutter') })
      .contentEndOffset(this.viewModel.users.length <= 1 ? this.viewportHeightVp : 0)
      .onAreaChange((_oldArea: Area, newArea: Area) => this.viewportHeightVp = Number(newArea.height))
      .scrollBar(BarState.Off)
  }
}
