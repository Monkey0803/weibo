import { DirectMessageConversation, DirectMessageRouteParam } from '../model/DirectMessageModels';
import { LoadState } from '../model/WeiboModels';
import { RouterConstants } from '../common/constants/RouterConstants';
import { authViewModel } from '../viewmodel/AuthViewModel';
import { directMessageListViewModel } from '../viewmodel/DirectMessageListViewModel';
import { safeArea } from '../service/SafeAreaController';
import { scrollers } from '../service/ScrollerRegistry';
import { ResponsiveContent } from './ResponsiveContent';
import { PostDateDisplay, PostDateFormatter, PostDateKind } from '../service/PostDateFormatter';

@ComponentV2
export struct DirectMessageListPageView {
  @Param navPathStack: NavPathStack = new NavPathStack();

  aboutToAppear(): void {
    if (authViewModel.loggedIn) {
      directMessageListViewModel.activate(authViewModel.userId);
    }
  }

  private open(item: DirectMessageConversation): void {
    const title: ResourceStr = item.user.name.length > 0 ? item.user.name :
      $r('app.string.notification_unknown_user');
    this.navPathStack.pushPath(new NavPathInfo(RouterConstants.PAGE_DIRECT_MESSAGE_THREAD,
      new DirectMessageRouteParam(item.user.id, title, item.user.avatarUrl)));
  }

  private countText(value: number): string {
    return value > 99 ? '99+' : value.toString();
  }

  private dateText(value: string): ResourceStr {
    const display: PostDateDisplay = PostDateFormatter.friendly(value);
    if (display.kind === PostDateKind.JUST_NOW) {
      return $r('app.string.post_date_just_now');
    }
    if (display.kind === PostDateKind.MINUTES_AGO) {
      return $r('app.string.post_date_minutes_ago', display.first);
    }
    if (display.kind === PostDateKind.HOURS_AGO) {
      return $r('app.string.post_date_hours_ago', display.first);
    }
    if (display.kind === PostDateKind.YESTERDAY) {
      return $r('app.string.post_date_yesterday');
    }
    if (display.kind === PostDateKind.MONTH_DAY) {
      return $r('app.string.post_date_month_day', display.first, display.second);
    }
    if (display.kind === PostDateKind.YEAR_MONTH_DAY) {
      return $r('app.string.post_date_year_month_day', display.first, display.second, display.third);
    }
    return display.raw;
  }

  @Builder
  private stateContent() {
    if (directMessageListViewModel.state === LoadState.LOADING) {
      ListItem() {
        Row() { LoadingProgress().width($r('app.float.progress_size')).height($r('app.float.progress_size')) }
          .width('100%').justifyContent(FlexAlign.Center).padding($r('app.float.space_xl'))
      }
    } else if (directMessageListViewModel.state === LoadState.EMPTY) {
      ListItem() {
        Text($r('app.string.direct_message_empty')).width('100%').textAlign(TextAlign.Center)
          .fontColor($r('app.color.hm_text_secondary')).padding($r('app.float.space_xl'))
      }
    } else if (directMessageListViewModel.state === LoadState.ERROR) {
      ListItem() {
        Column({ space: $r('app.float.space_m') }) {
          Text(directMessageListViewModel.errorMessage.length > 0 ? directMessageListViewModel.errorMessage :
            $r('app.string.direct_message_unavailable'))
            .fontColor($r('app.color.hm_error')).textAlign(TextAlign.Center)
          Button($r('app.string.action_retry')).buttonStyle(ButtonStyleMode.TEXTUAL)
            .onClick(() => directMessageListViewModel.activate(authViewModel.userId))
        }.width('100%').padding($r('app.float.space_xl'))
      }
    }
  }

  @Builder
  private conversationItem(item: DirectMessageConversation) {
    ListItem() {
      Row({ space: $r('app.float.space_m') }) {
        Image(item.user.avatarUrl)
          .width($r('app.float.avatar_size')).height($r('app.float.avatar_size'))
          .borderRadius($r('app.float.avatar_size')).objectFit(ImageFit.Cover)
        Column({ space: $r('app.float.space_xs') }) {
          Row() {
            Text(item.user.name.length > 0 ? item.user.name : $r('app.string.notification_unknown_user'))
              .fontWeight(FontWeight.Medium).fontColor($r('app.color.hm_text_primary'))
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
            if (item.lastMessage.createdAt.length > 0) {
              Text(this.dateText(item.lastMessage.createdAt)).fontSize($r('app.float.font_size_metric'))
                .fontColor($r('app.color.hm_text_secondary')).maxLines(1)
            }
          }.width('100%')
          Row({ space: $r('app.float.space_s') }) {
            Text(item.lastMessage.text.length > 0 ? item.lastMessage.text : $r('app.string.direct_message_no_preview'))
              .fontSize($r('app.float.font_size_body')).fontColor($r('app.color.hm_text_secondary'))
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
            if (item.unreadCount > 0) {
              Text(this.countText(item.unreadCount)).fontSize($r('app.float.font_size_metric')).fontColor(Color.White)
                .padding({ left: $r('app.float.space_xs'), right: $r('app.float.space_xs') })
                .height($r('app.float.icon_size_small')).backgroundColor($r('app.color.hm_brand'))
                .borderRadius($r('app.float.icon_size_small'))
            }
          }.width('100%')
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        SymbolGlyph($r('sys.symbol.chevron_right'))
          .fontSize($r('app.float.icon_size_small')).fontColor([$r('app.color.hm_text_secondary')])
      }
      .width('100%').padding($r('app.float.space_m'))
      .margin({ bottom: $r('app.float.space_s') })
      .backgroundColor($r('app.color.hm_card_background'))
      .borderRadius($r('app.float.radius_card'))
      .onClick(() => this.open(item))
    }
  }

  build() {
    ResponsiveContent() {
      Refresh({ refreshing: directMessageListViewModel.refreshing,
        promptText: $r('app.string.pull_to_refresh') }) {
        List({ space: 0, scroller: scrollers.directMessages }) {
          ListItem() { Row().height(safeArea.contentTopInsetVp) }
          this.stateContent()
          ForEach(directMessageListViewModel.items, (item: DirectMessageConversation) => {
            this.conversationItem(item)
          }, (item: DirectMessageConversation): string => item.user.id)
          if (directMessageListViewModel.loadingMore) {
            ListItem() {
              Row() { LoadingProgress().width($r('app.float.progress_size')).height($r('app.float.progress_size')) }
                .width('100%').justifyContent(FlexAlign.Center).padding($r('app.float.space_m'))
            }
          } else if (directMessageListViewModel.loadMoreFailed) {
            ListItem() {
              Button($r('app.string.action_retry')).buttonStyle(ButtonStyleMode.TEXTUAL)
                .width('100%').onClick(() => directMessageListViewModel.loadMore())
            }
          }
          ListItem() { Row().height(safeArea.contentBottomInsetVp) }
        }
        .width('100%').height('100%')
        .edgeEffect(EdgeEffect.Spring)
        .onReachEnd(() => directMessageListViewModel.loadMore())
      }
      .width('100%').height('100%')
      .onRefreshing(() => directMessageListViewModel.refresh())
    }
  }
}
