import { AppIconButton } from '../common/components/AppIconButton';
import { AppIcon } from '../common/components/AppIcon';
import { AppIconName } from '../common/constants/AppIconName';
import { SocialUserRow } from './SocialUserRow';
import { AppTextStyle, AppTextRole } from '../common/styles/AppVisualStyles';
import { LoadState, SocialListRouteParam, WeiboUser } from '../model/WeiboModels';
import { SocialListViewModel } from '../viewmodel/SocialListViewModel';
import { scrollers } from '../service/ScrollerRegistry';
import { safeArea } from '../service/SafeAreaController';
import { CommonConstants } from '../common/constants/CommonConstants';
import { ThemeColorController } from '../service/ThemeColorController';
import { ResponsiveContent } from './ResponsiveContent';
import { AppVirtualPagedList } from '../common/components/AppVirtualPagedList';
import { ListItemKeys } from '../service/ListItemKeys';

@ComponentV2
export struct SocialListPageView {
  @Param navPathStack: NavPathStack = new NavPathStack();
  @Param routeParam: SocialListRouteParam = new SocialListRouteParam('', 0, '');
  private viewModel: SocialListViewModel = new SocialListViewModel();
  @Local viewportHeightVp: number = 0;

  aboutToAppear(): void {
    this.viewModel.load(this.routeParam.userId, this.routeParam.kind);
  }

  @Styles
  private cardSurface() {
    .width('100%')
    .padding($r('app.float.list_card_padding'))
    .backgroundColor($r('app.color.hm_card_glass'))
    .borderRadius($r('app.float.radius_list_card'))
    .margin({ bottom: $r('app.float.space_8') })
  }

  @Builder
  private listLeadingContent() {
    ListItem() { Row().height(safeArea.contentTopInsetVp) }
      .margin({ bottom: $r('app.float.space_16') })
    if (this.viewModel.state === LoadState.LOADING) {
      ListItem() {
        Column({ space: $r('app.float.space_12') }) {
          LoadingProgress().width($r('app.float.progress_size')).height($r('app.float.progress_size'))
            .color(ThemeColorController.brand())
          Text($r('app.string.loading'))
            .attributeModifier(new AppTextStyle(AppTextRole.SECONDARY)).fontColor($r('app.color.hm_text_secondary'))
        }.cardSurface().padding($r('app.float.space_20'))
      }
    } else if (this.viewModel.state === LoadState.EMPTY) {
      ListItem() {
        Column({ space: $r('app.float.space_12') }) {
          AppIcon({ icon: AppIconName.PERSON, iconSize: $r('app.float.icon_hero_size'), tint: $r('app.color.hm_text_secondary') })
          Text($r('app.string.empty_social_list'))
            .attributeModifier(new AppTextStyle(AppTextRole.BODY)).fontColor($r('app.color.hm_text_secondary'))
            .textAlign(TextAlign.Center)
        }.cardSurface().padding($r('app.float.space_20'))
      }
    } else if (this.viewModel.state === LoadState.ERROR) {
      ListItem() {
        Column({ space: $r('app.float.space_12') }) {
          Text(this.viewModel.errorMessage.length > 0
            ? this.viewModel.errorMessage : $r('app.string.error_api_unavailable'))
            .attributeModifier(new AppTextStyle(AppTextRole.SECONDARY)).fontColor($r('app.color.hm_text_secondary'))
            .textAlign(TextAlign.Center)
          AppIconButton({ icon: AppIconName.REFRESH, label: $r('app.string.action_retry'), tint: ThemeColorController.brand(),
            onTap: (): void => { this.viewModel.load(this.routeParam.userId, this.routeParam.kind); } })
        }.cardSurface().padding($r('app.float.space_20'))
      }
    }
  }

  @Builder
  private userItem(item: RepeatItem<string>, _scrolling: boolean) {
    this.renderUser(ListItemKeys.userAtKey(this.viewModel.users, item.index, item.item))
  }

  @Builder
  private renderUser(user: WeiboUser | undefined) {
    if (user !== undefined) { SocialUserRow({ user: user, navPathStack: this.navPathStack }) }
  }

  @Builder
  private listTrailingContent() {
    if (this.viewModel.users.length === 0) {
      ListItem() { Row().height(CommonConstants.shortContentScrollDistance(this.viewportHeightVp)) }
    }
    if (this.viewModel.loadingMore) {
      ListItem() {
        Row({ space: $r('app.float.space_8') }) {
          LoadingProgress().width($r('app.float.progress_size')).height($r('app.float.progress_size'))
          Text($r('app.string.loading_more')).attributeModifier(new AppTextStyle(AppTextRole.BODY)).fontColor($r('app.color.hm_text_secondary'))
        }.cardSurface().justifyContent(FlexAlign.Center)
      }
    } else if (this.viewModel.loadMoreFailed) {
      ListItem() {
        Column({ space: $r('app.float.space_8') }) {
          Text(this.viewModel.loadMoreErrorMessage.length > 0
            ? this.viewModel.loadMoreErrorMessage : $r('app.string.error_api_unavailable')).attributeModifier(new AppTextStyle(AppTextRole.BODY))
            .fontColor($r('app.color.hm_error')).textAlign(TextAlign.Center)
          AppIconButton({ icon: AppIconName.REFRESH, label: $r('app.string.action_retry'),
            onTap: (): void => { this.viewModel.loadMore(); } })
        }.cardSurface()
      }
    }
    ListItem() { Row().height($r('app.float.space_16')) }
  }

  build() {
    ResponsiveContent() {
      AppVirtualPagedList({
        itemKeys: ListItemKeys.users(this.viewModel.users),
        scroller: scrollers.socialList,
        cachedCount: CommonConstants.LIGHT_LIST_CACHED_COUNT,
        prefetchDistance: CommonConstants.LIGHT_LIST_PREFETCH_DISTANCE,
        hasMore: this.viewModel.hasMore,
        loadingMore: this.viewModel.loadingMore,
        loadMoreBlocked: this.viewModel.loadMoreFailed,
        contentEndOffset: this.viewModel.users.length <= 1 ? this.viewportHeightVp : 0,
        leadingContent: this.listLeadingContent.bind(this),
        itemContent: this.userItem.bind(this),
        trailingContent: this.listTrailingContent.bind(this),
        onLoadMore: () => this.viewModel.loadMore(),
        onViewportHeightChanged: (heightVp: number) => this.viewportHeightVp = heightVp
      })
    }
  }
}
