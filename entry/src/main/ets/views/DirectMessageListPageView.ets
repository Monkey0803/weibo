import { AppCardStyle, AppCardRole } from '../common/styles/AppVisualStyles';
import { AppUnreadBadge } from '../common/components/AppUnreadBadge';
import { AppTextStyle, AppTextRole } from '../common/styles/AppVisualStyles';
import { DirectMessageConversation, DirectMessageRouteParam } from '../model/DirectMessageModels';
import { LoadState } from '../model/WeiboModels';
import { RouterConstants } from '../common/constants/RouterConstants';
import { authViewModel } from '../viewmodel/AuthViewModel';
import { directMessageListViewModel } from '../viewmodel/DirectMessageListViewModel';
import { safeArea } from '../service/SafeAreaController';
import { scrollers } from '../service/ScrollerRegistry';
import { ResponsiveContent } from './ResponsiveContent';
import { ThemeColorController } from '../service/ThemeColorController';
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
          .width('100%').justifyContent(FlexAlign.Center).padding($r('app.float.space_20'))
      }
    } else if (directMessageListViewModel.state === LoadState.EMPTY) {
      ListItem() {
        Text($r('app.string.direct_message_empty')).attributeModifier(new AppTextStyle(AppTextRole.BODY)).width('100%').textAlign(TextAlign.Center)
          .fontColor($r('app.color.hm_text_secondary')).padding($r('app.float.space_20'))
      }
    } else if (directMessageListViewModel.state === LoadState.ERROR) {
      ListItem() {
        Column({ space: $r('app.float.space_12') }) {
          Text(directMessageListViewModel.errorMessage.length > 0 ? directMessageListViewModel.errorMessage :
            $r('app.string.direct_message_unavailable')).attributeModifier(new AppTextStyle(AppTextRole.BODY))
            .fontColor($r('app.color.hm_error')).textAlign(TextAlign.Center)
          Button($r('app.string.action_retry')).fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
            .type(ButtonType.Normal).borderRadius($r('app.float.radius_control'))
            .padding({ left: $r('app.float.space_16'), right: $r('app.float.space_16'),
              top: $r('app.float.space_8'), bottom: $r('app.float.space_8') }).buttonStyle(ButtonStyleMode.TEXTUAL)
            .onClick(() => directMessageListViewModel.activate(authViewModel.userId))
          .constraintSize({ minHeight: $r('app.float.control_min_height') })
        }.width('100%').padding($r('app.float.space_20'))
      }
    }
  }

  @Builder
  private conversationItem(item: DirectMessageConversation) {
    ListItem() {
      Row({ space: $r('app.float.space_12') }) {
        Image(item.user.avatarUrl)
          .width($r('app.float.avatar_list_size'))
          .height($r('app.float.avatar_list_size'))
          .borderRadius('50%')
          .objectFit(ImageFit.Cover)
          .flexShrink(0)
        Column({ space: $r('app.float.space_4') }) {
          Text(item.user.name.length > 0 ? item.user.name : $r('app.string.notification_unknown_user'))
            .width('100%')
            .attributeModifier(new AppTextStyle(AppTextRole.BODY))
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.hm_text_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(item.lastMessage.text.length > 0 ? item.lastMessage.text : $r('app.string.direct_message_no_preview'))
            .width('100%')
            .attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
            .fontColor($r('app.color.hm_text_secondary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        if (item.lastMessage.createdAt.length > 0 || item.unreadCount > 0) {
          Column({ space: $r('app.float.space_8') }) {
            if (item.lastMessage.createdAt.length > 0) {
              Text(this.dateText(item.lastMessage.createdAt))
                .attributeModifier(new AppTextStyle(AppTextRole.METADATA))
                .fontColor($r('app.color.hm_text_secondary'))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            if (item.unreadCount > 0) {
              AppUnreadBadge({ count: item.unreadCount })
            }
          }
          .constraintSize({ minHeight: $r('app.float.direct_message_meta_min_height'), maxWidth: '33.33%' })
          .justifyContent(FlexAlign.SpaceBetween)
          .alignItems(HorizontalAlign.End)
          .flexShrink(0)
        }
      }
      .width('100%')
      .constraintSize({ minHeight: $r('app.float.row_social_min_height') })
      .attributeModifier(new AppCardStyle(AppCardRole.LIST))
      .alignItems(VerticalAlign.Center)
      .backgroundColor($r('app.color.hm_card_background'))
      .borderRadius($r('app.float.radius_list_card'))
      .onClick((): void => this.open(item))
    }
    .padding({ left: $r('app.float.page_gutter'), right: $r('app.float.page_gutter'),
      bottom: $r('app.float.list_card_gap') })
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
                .width('100%').justifyContent(FlexAlign.Center).attributeModifier(new AppCardStyle(AppCardRole.LIST))
            }
          } else if (directMessageListViewModel.loadMoreFailed) {
            ListItem() {
              Button($r('app.string.action_retry')).fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
                .type(ButtonType.Normal).borderRadius($r('app.float.radius_control'))
                .padding({ left: $r('app.float.space_16'), right: $r('app.float.space_16'),
                  top: $r('app.float.space_8'), bottom: $r('app.float.space_8') }).buttonStyle(ButtonStyleMode.TEXTUAL)
                .width('100%').onClick(() => directMessageListViewModel.loadMore())
              .constraintSize({ minHeight: $r('app.float.control_min_height') })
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
