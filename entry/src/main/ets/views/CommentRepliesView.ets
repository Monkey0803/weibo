import { FailurePresentation } from '../service/FailurePresentation';
import { AppIconName } from '../common/constants/AppIconName';
import { AppIconButton } from '../common/components/AppIconButton';
import { AppVirtualPagedList } from '../common/components/AppVirtualPagedList';
import { CommonConstants } from '../common/constants/CommonConstants';
import { RouterConstants } from '../common/constants/RouterConstants';
import { AppTextRole, AppTextStyle } from '../common/styles/AppVisualStyles';
import { LoadState } from '../model/WeiboModels';
import { ListItemKeys } from '../service/ListItemKeys';
import { safeArea } from '../service/SafeAreaController';
import { ThemeColorController } from '../service/ThemeColorController';
import { CommentRepliesViewModel } from '../viewmodel/CommentRepliesViewModel';
import { CommentItemView } from './CommentItemView';
import { ResponsiveContent } from './ResponsiveContent';

@ComponentV2
export struct CommentRepliesView {
  @Param model: CommentRepliesViewModel = new CommentRepliesViewModel();
  @Param navPathStack: NavPathStack = new NavPathStack();
  @Event onNavigate: (action: () => void) => void = (action: () => void): void => action();
  private scroller: Scroller = new Scroller();

  private retry(): void {
    if (this.model.authRequired) {
      this.onNavigate((): void => {
        this.navPathStack.pushPath(new NavPathInfo(RouterConstants.PAGE_LOGIN, ''));
      });
    } else if (this.model.loadMoreFailed) {
      this.model.loadMore();
    } else {
      this.model.reload();
    }
  }

  @Builder
  private loading() {
    Row({ space: $r('app.float.icon_text_gap') }) {
      LoadingProgress().width($r('app.float.progress_size')).height($r('app.float.progress_size'))
      Text($r('app.string.loading'))
        .attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
        .fontColor($r('app.color.hm_text_secondary'))
    }.width('100%').justifyContent(FlexAlign.Center).padding($r('app.float.space_16'))
  }

  @Builder
  private error() {
    Column({ space: $r('app.float.space_8') }) {
      Text(FailurePresentation.read(this.model.failureKind, $r('app.string.error_api_unavailable')))
        .attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
        .fontColor($r('app.color.hm_text_secondary'))
        .textAlign(TextAlign.Center)
      AppIconButton({ icon: this.model.authRequired ? AppIconName.LOGIN : AppIconName.REFRESH, label: this.model.authRequired ? $r('app.string.action_login') : $r('app.string.action_retry'), tint: ThemeColorController.brand(),
        onTap: (): void => { this.retry(); } })
    }.width('100%').padding($r('app.float.space_16'))
  }

  @Builder
  private leadingContent() {
    ListItem() {
      CommentItemView({
        comment: this.model.comment,
        navPathStack: this.navPathStack,
        onNavigate: (action: () => void): void => this.onNavigate(action)
      })
    }
    ListItem() {
      Text($r('app.string.replies_list_heading'))
        .attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.hm_text_secondary'))
        .width('100%')
        .padding({ top: $r('app.float.space_16'), bottom: $r('app.float.space_8') })
        .border({ width: { top: $r('app.float.stroke_width') }, color: $r('app.color.hm_divider') })
    }
    if (this.model.state === LoadState.LOADING) {
      ListItem() { this.loading() }
    } else if (this.model.state === LoadState.ERROR) {
      ListItem() { this.error() }
    }
  }

  @Builder
  private replyItem(item: RepeatItem<string>, _scrolling: boolean) {
    Column() {
      CommentItemView({
        comment: this.model.items[item.index],
        navPathStack: this.navPathStack,
        onNavigate: (action: () => void): void => this.onNavigate(action)
      })
      Divider().color($r('app.color.hm_divider'))
        .margin({ left: $r('app.float.detail_comment_indent') })
    }
  }

  @Builder
  private trailingContent() {
    if (this.model.loadingMore) {
      ListItem() { this.loading() }
    } else if (this.model.loadMoreFailed) {
      ListItem() { this.error() }
    } else if (this.model.manualMoreRequired) {
      ListItem() {
        Button($r('app.string.action_load_more_replies'))
          .fontSize($r('app.float.type_body_size'))
          .labelStyle({ maxLines: 2 })
          .type(ButtonType.Normal)
          .buttonStyle(ButtonStyleMode.TEXTUAL)
          .fontColor(ThemeColorController.brand())
          .width('100%')
          .borderRadius($r('app.float.radius_control'))
          .constraintSize({ minHeight: $r('app.float.control_min_height') })
          .onClick((): void => { this.model.continueLoading(); })
      }
    } else if (this.model.paginationStalled) {
      ListItem() {
        Text($r('app.string.replies_pagination_stalled'))
          .attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
          .fontColor($r('app.color.hm_text_secondary'))
          .padding($r('app.float.space_16'))
      }
      ListItem() {
        Button($r('app.string.replies_reload')).buttonStyle(ButtonStyleMode.TEXTUAL)
          .constraintSize({ minHeight: $r('app.float.control_min_height') })
          .onClick((): void => { this.model.reload(); })
      }
    } else if (!this.model.hasMore && (this.model.state === LoadState.READY || this.model.state === LoadState.EMPTY)) {
      ListItem() {
        Text($r('app.string.replies_visible_end', this.model.items.length))
          .attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
          .fontColor($r('app.color.hm_text_secondary'))
          .width('100%')
          .textAlign(TextAlign.Center)
          .padding($r('app.float.space_16'))
      }
    }
  }

  build() {
    ResponsiveContent() {
      Column() {
        Text($r('app.string.replies_sheet_title', Math.max(this.model.comment.replyCount, this.model.comment.replies.length)))
          .attributeModifier(new AppTextStyle(AppTextRole.SECTION))
          .fontColor($r('app.color.hm_text_primary'))
          .width('100%')
          .padding({ left: $r('app.float.page_gutter'), right: $r('app.float.icon_button_size'),
            top: $r('app.float.space_12'), bottom: $r('app.float.space_12') })
        AppVirtualPagedList({
          itemKeys: ListItemKeys.comments(this.model.items),
          scroller: this.scroller,
          // 原共享列表的 Builder 索引按值传递，关闭节点复用以避免回收后读取旧索引。
          reuseItems: false,
          cachedCount: CommonConstants.LIGHT_LIST_CACHED_COUNT,
          prefetchDistance: CommonConstants.LIGHT_LIST_PREFETCH_DISTANCE,
          hasMore: this.model.hasMore,
          loadingMore: this.model.loadingMore,
          loadMoreBlocked: this.model.loadMoreFailed || this.model.manualMoreRequired,
          contentEndOffset: safeArea.bottomInsetVp,
          leadingContent: this.leadingContent.bind(this),
          itemContent: this.replyItem.bind(this),
          trailingContent: this.trailingContent.bind(this),
          onLoadMore: (): void => { this.model.loadMore(); }
        }).layoutWeight(1)
      }.width('100%').height('100%')
    }
  }
}
