import { AppIconName } from '../common/constants/AppIconName';
import { AppIcon } from '../common/components/AppIcon';
import { AppTextStyle, AppTextRole } from '../common/styles/AppVisualStyles';
import { SegmentButtonV2Items } from '@kit.ArkUI';
import { NotificationKind, WeiboNotification } from '../model/NotificationModels';
import { LoadState, PostRouteParam, Result, WeiboPost } from '../model/WeiboModels';
import { RouterConstants } from '../common/constants/RouterConstants';
import { CommonConstants } from '../common/constants/CommonConstants';
import { AppSegmentButton } from '../common/components/AppSegmentButton';
import { AppVirtualPagedList } from '../common/components/AppVirtualPagedList';
import { authViewModel } from '../viewmodel/AuthViewModel';
import { notificationCenterViewModel } from '../viewmodel/NotificationCenterViewModel';
import { scrollers } from '../service/ScrollerRegistry';
import { safeArea } from '../service/SafeAreaController';
import { ListItemKeys } from '../service/ListItemKeys';
import { notificationService } from '../service/NotificationService';
import { NotificationPostViewModel } from '../viewmodel/NotificationPostViewModel';
import { ResponsiveContent } from './ResponsiveContent';

@ComponentV2
export struct NotificationCenterPageView {
  @Param navPathStack: NavPathStack = new NavPathStack();
  @Local viewportHeightVp: number = 0;
  private opener: NotificationPostViewModel = new NotificationPostViewModel();
  private active: boolean = false;
  private generation: number = 0;

  @Computed
  get segments(): SegmentButtonV2Items {
    return new SegmentButtonV2Items([
      { text: notificationCenterViewModel.unreadAvailable ? $r('app.string.notification_tab_comments_count',
        this.countText(notificationCenterViewModel.counts.comments)) : $r('app.string.notification_tab_comments') },
      { text: notificationCenterViewModel.unreadAvailable ? $r('app.string.notification_tab_likes_count',
        this.countText(notificationCenterViewModel.counts.likes)) : $r('app.string.notification_tab_likes') },
      { text: notificationCenterViewModel.unreadAvailable ? $r('app.string.notification_tab_mentions_count',
        this.countText(notificationCenterViewModel.counts.mentions)) : $r('app.string.notification_tab_mentions') }
    ]);
  }

  aboutToAppear(): void {
    this.active = true;
    this.generation++;
    if (authViewModel.loggedIn) {
      notificationCenterViewModel.activate(authViewModel.userId);
    }
  }

  aboutToDisappear(): void {
    this.active = false;
    this.invalidateOpen();
  }

  private countText(count: number): string {
    return count > 99 ? '99+' : count.toString();
  }

  private actionText(kind: NotificationKind): ResourceStr {
    if (kind === NotificationKind.LIKE) {
      return $r('app.string.notification_action_liked');
    }
    if (kind === NotificationKind.MENTION) {
      return $r('app.string.notification_action_mentioned');
    }
    return $r('app.string.notification_action_commented');
  }

  private invalidateOpen(): void { this.generation++; this.opener.invalidate(); }

  private refresh(): void { this.invalidateOpen(); notificationCenterViewModel.refresh(); }

  private selectTab(index: number): void {
    this.invalidateOpen();
    if (index === 1) {
      notificationCenterViewModel.select(NotificationKind.LIKE);
    } else if (index === 2) {
      notificationCenterViewModel.select(NotificationKind.MENTION);
    } else {
      notificationCenterViewModel.select(NotificationKind.COMMENT);
    }
  }

  private async openPost(item: WeiboNotification): Promise<void> {
    if (item.targetPostId.length === 0 || this.opener.openingPostId.length > 0) {
      return;
    }
    const generation: number = this.generation;
    const result: Result<WeiboPost> = await this.opener.open(item.targetPostId);
    if (!this.active || generation !== this.generation) { return; }
    if (result.success && result.data) {
      this.navPathStack.pushPath(new NavPathInfo(RouterConstants.PAGE_DETAIL,
        new PostRouteParam(result.data, false)));
    } else {
      notificationService.showError(this.getUIContext(), result.message.length > 0
        ? result.message : $r('app.string.notification_open_failed'));
    }
  }

  @Builder
  private listLeadingContent() {
    ListItem() { Row().height(safeArea.contentTopInsetVp) }
      .margin({ bottom: $r('app.float.space_12') })
    ListItem() {
      Row({ space: $r('app.float.space_12') }) {
        AppIcon({ icon: AppIconName.DIRECT_MESSAGES, iconSize: $r('app.float.icon_primary_size'), tint: $r('app.color.hm_brand') })
        Column({ space: $r('app.float.label_gap') }) {
          Text($r('app.string.direct_message_title')).attributeModifier(new AppTextStyle(AppTextRole.BODY)).fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.hm_text_primary'))
          Text($r('app.string.direct_message_entry_hint')).attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
            .fontColor($r('app.color.hm_text_secondary'))
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        AppIcon({ icon: AppIconName.RIGHT, iconSize: $r('app.float.icon_disclosure_size'), tint: $r('app.color.hm_text_secondary') })
      }
      .width('100%').padding($r('app.float.list_card_padding'))
      .margin({ bottom: $r('app.float.space_12') })
      .backgroundColor($r('app.color.hm_card_background'))
      .borderRadius($r('app.float.radius_list_card'))
      .onClick(() => this.navPathStack.pushPath(new NavPathInfo(RouterConstants.PAGE_DIRECT_MESSAGES, '')))
    }
    ListItem() {
      Column() {
        AppSegmentButton({
          items: this.segments,
          selectedIndex: notificationCenterViewModel.kind,
          onSelectedIndexChange: (index: number): void => this.selectTab(index)
        })
      }
      .width('100%')
      .margin({ bottom: $r('app.float.space_12') })
    }
    if (notificationCenterViewModel.state === LoadState.LOADING) {
      ListItem() {
        Row() { LoadingProgress().width($r('app.float.progress_size')).height($r('app.float.progress_size')) }
          .width('100%').justifyContent(FlexAlign.Center).padding($r('app.float.space_20'))
      }
    } else if (notificationCenterViewModel.state === LoadState.EMPTY) {
      ListItem() {
        Text($r('app.string.notification_empty')).attributeModifier(new AppTextStyle(AppTextRole.BODY)).width('100%').textAlign(TextAlign.Center)
          .fontColor($r('app.color.hm_text_secondary')).padding($r('app.float.space_20'))
      }
    } else if (notificationCenterViewModel.state === LoadState.ERROR) {
      ListItem() {
        Column({ space: $r('app.float.space_12') }) {
          Text(notificationCenterViewModel.errorMessage.length > 0
            ? notificationCenterViewModel.errorMessage : $r('app.string.error_api_unavailable')).attributeModifier(new AppTextStyle(AppTextRole.BODY))
            .fontColor($r('app.color.hm_error')).textAlign(TextAlign.Center)
          Button($r('app.string.action_retry')).fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
            .type(ButtonType.Normal).borderRadius($r('app.float.radius_control'))
            .padding({ left: $r('app.float.space_16'), right: $r('app.float.space_16'),
              top: $r('app.float.space_8'), bottom: $r('app.float.space_8') }).buttonStyle(ButtonStyleMode.TEXTUAL)
            .onClick(() => notificationCenterViewModel.load(false))
          .constraintSize({ minHeight: $r('app.float.control_min_height') })
        }.width('100%').padding($r('app.float.space_20'))
      }
    }
  }

  @Builder
  private notificationItem(item: RepeatItem<string>, _scrolling: boolean) {
    Row({ space: $r('app.float.space_12') }) {
      Image(notificationCenterViewModel.items[item.index].actor.avatarUrl)
        .width($r('app.float.avatar_list_size')).height($r('app.float.avatar_list_size'))
        .borderRadius('50%').objectFit(ImageFit.Cover)
      Column({ space: $r('app.float.space_4') }) {
        Row({ space: $r('app.float.space_4') }) {
          Text(notificationCenterViewModel.items[item.index].actor.name.length > 0
            ? notificationCenterViewModel.items[item.index].actor.name : $r('app.string.notification_unknown_user')).attributeModifier(new AppTextStyle(AppTextRole.BODY))
            .fontWeight(FontWeight.Medium).fontColor($r('app.color.hm_text_primary'))
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(this.actionText(notificationCenterViewModel.items[item.index].kind))
            .attributeModifier(new AppTextStyle(AppTextRole.SECONDARY)).fontColor($r('app.color.hm_text_secondary'))
        }
        if (notificationCenterViewModel.items[item.index].text.length > 0) {
          Text(notificationCenterViewModel.items[item.index].text)
            .attributeModifier(new AppTextStyle(AppTextRole.BODY)).fontColor($r('app.color.hm_text_primary'))
            .maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        if (notificationCenterViewModel.items[item.index].targetPostText.length > 0) {
          Text(notificationCenterViewModel.items[item.index].targetPostText)
            .attributeModifier(new AppTextStyle(AppTextRole.SECONDARY)).fontColor($r('app.color.hm_text_secondary'))
            .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
            .padding($r('app.float.space_8')).width('100%')
            .backgroundColor($r('app.color.hm_card_glass'))
            .borderRadius($r('app.float.radius_media'))
        }
        if (notificationCenterViewModel.items[item.index].createdAt.length > 0) {
          Text(notificationCenterViewModel.items[item.index].createdAt)
            .attributeModifier(new AppTextStyle(AppTextRole.METADATA)).fontColor($r('app.color.hm_text_secondary'))
        }
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)
      if (this.opener.openingPostId === notificationCenterViewModel.items[item.index].targetPostId &&
        this.opener.openingPostId.length > 0) {
        LoadingProgress().width($r('app.float.progress_size')).height($r('app.float.progress_size'))
      } else if (notificationCenterViewModel.items[item.index].targetPostId.length > 0) {
        AppIcon({ icon: AppIconName.RIGHT, iconSize: $r('app.float.icon_disclosure_size'), tint: $r('app.color.hm_text_secondary') })
      }
    }
    .width('100%').padding($r('app.float.list_card_padding'))
    .margin({ bottom: $r('app.float.space_8') })
    .backgroundColor($r('app.color.hm_card_background'))
    .borderRadius($r('app.float.radius_list_card'))
    .onClick(() => this.openPost(notificationCenterViewModel.items[item.index]))
  }

  @Builder
  private listTrailingContent() {
    if (notificationCenterViewModel.items.length === 0) {
      ListItem() { Row().height(CommonConstants.shortContentScrollDistance(this.viewportHeightVp)) }
    }
    if (notificationCenterViewModel.loadingMore) {
      ListItem() {
        Row({ space: $r('app.float.space_8') }) {
          LoadingProgress().width($r('app.float.progress_size')).height($r('app.float.progress_size'))
          Text($r('app.string.loading_more')).attributeModifier(new AppTextStyle(AppTextRole.BODY)).fontColor($r('app.color.hm_text_secondary'))
        }.width('100%').justifyContent(FlexAlign.Center).padding($r('app.float.list_card_padding'))
      }
    } else if (notificationCenterViewModel.loadMoreFailed) {
      ListItem() {
        Column({ space: $r('app.float.space_8') }) {
          Text(notificationCenterViewModel.loadMoreErrorMessage.length > 0
            ? notificationCenterViewModel.loadMoreErrorMessage : $r('app.string.error_api_unavailable')).attributeModifier(new AppTextStyle(AppTextRole.BODY))
            .fontColor($r('app.color.hm_error')).textAlign(TextAlign.Center)
          Button($r('app.string.action_retry')).fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
            .type(ButtonType.Normal).borderRadius($r('app.float.radius_control'))
            .padding({ left: $r('app.float.space_16'), right: $r('app.float.space_16'),
              top: $r('app.float.space_8'), bottom: $r('app.float.space_8') }).buttonStyle(ButtonStyleMode.TEXTUAL)
            .onClick(() => notificationCenterViewModel.loadMore())
          .constraintSize({ minHeight: $r('app.float.control_min_height') })
        }.width('100%').padding($r('app.float.list_card_padding'))
      }
    }
  }

  build() {
    ResponsiveContent() {
      Refresh({ refreshing: notificationCenterViewModel.refreshing,
        promptText: $r('app.string.pull_to_refresh') }) {
        AppVirtualPagedList({
          itemKeys: ListItemKeys.notifications(notificationCenterViewModel.items),
          scroller: scrollers.notifications,
          cachedCount: CommonConstants.LIGHT_LIST_CACHED_COUNT,
          prefetchDistance: CommonConstants.LIGHT_LIST_PREFETCH_DISTANCE,
          hasMore: notificationCenterViewModel.hasMore,
          loadingMore: notificationCenterViewModel.loadingMore,
          loadMoreBlocked: notificationCenterViewModel.loadMoreFailed,
          springEdgeEffect: true,
          contentEndOffset: notificationCenterViewModel.items.length <= 1 ? this.viewportHeightVp : 0,
          leadingContent: this.listLeadingContent.bind(this),
          itemContent: this.notificationItem.bind(this),
          trailingContent: this.listTrailingContent.bind(this),
          onLoadMore: (): void => { notificationCenterViewModel.loadMore(); },
          onViewportHeightChanged: (heightVp: number): void => { this.viewportHeightVp = heightVp; }
        })
      }
      .width('100%').height('100%')
      .onRefreshing(() => this.refresh())
    }
  }
}
