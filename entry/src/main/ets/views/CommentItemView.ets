import { AppIconName } from '../common/constants/AppIconName';
import { AppIcon } from '../common/components/AppIcon';
import { AppMenu } from '../common/components/AppMenu';
import { MenuItemSpec, MenuSpec } from '../common/components/MenuSpec';
import { SocialRichText } from '../common/components/SocialRichText';
import { AppTextRole, AppTextStyle } from '../common/styles/AppVisualStyles';
import { CommonConstants } from '../common/constants/CommonConstants';
import { RouterConstants } from '../common/constants/RouterConstants';
import { appSettings } from '../model/AppSettings';
import { UserRouteParam, WeiboComment, WeiboUser } from '../model/WeiboModels';
import { contentActionService } from '../service/ContentActionService';
import { MaterialController } from '../service/MaterialController';
import { notificationService } from '../service/NotificationService';
import { PostDateFormatter } from '../service/PostDateFormatter';
import { ThemeColorController } from '../service/ThemeColorController';

/** 主评论、弹层原评论与回复共用的阅读行。 */
@ComponentV2
export struct CommentItemView {
  @Param comment: WeiboComment = new WeiboComment();
  @Param navPathStack: NavPathStack = new NavPathStack();
  @Param showPreview: boolean = false;
  @Event onOpenReplies: () => void = (): void => {};
  @Event onNavigate: (action: () => void) => void = (action: () => void): void => action();

  private openUser(user: WeiboUser): void {
    this.onNavigate((): void => {
      this.navPathStack.pushPath(new NavPathInfo(RouterConstants.PAGE_PROFILE,
        new UserRouteParam(user.id, user.name)));
    });
  }

  private async copyText(): Promise<void> {
    const success: boolean = await contentActionService.copy(this.comment.text);
    if (success) {
      notificationService.showSuccess(this.getUIContext(), $r('app.string.notice_copied'));
    } else {
      notificationService.showError(this.getUIContext(), $r('app.string.notice_copy_failed'));
    }
  }

  private menuSpec(): MenuSpec {
    return MenuSpec.fromItems([
      new MenuItemSpec('author', $r('app.string.action_view_author'), (): void => this.openUser(this.comment.user)).withIcon(AppIconName.VIEW_AUTHOR),
      new MenuItemSpec('copy', $r('app.string.action_copy_text'), (): void => { this.copyText(); }).withIcon(AppIconName.COPY_TEXT)
    ]);
  }

  private previewReplies(): WeiboComment[] {
    return this.comment.replies.slice(0, CommonConstants.COMMENT_REPLY_PREVIEW_COUNT);
  }

  @Builder
  private commentMenu() {
    AppMenu(this.menuSpec());
  }

  @Builder
  private preview() {
    Column({ space: $r('app.float.space_8') }) {
      ForEach(this.previewReplies(), (reply: WeiboComment) => {
        Column({ space: $r('app.float.label_gap') }) {
          Text(reply.user.name)
            .attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
            .fontWeight(FontWeight.Medium)
            .fontColor(ThemeColorController.brand())
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .onClick((): void => this.openUser(reply.user))
          SocialRichText({
            text: reply.text,
            entities: reply.textEntities,
            fontSize: $r('app.float.type_secondary_size'),
            lineHeight: $r('app.float.type_secondary_line_height'),
            brandColor: ThemeColorController.brand(),
            navPathStack: this.navPathStack,
            maxLines: CommonConstants.COMMENT_REPLY_PREVIEW_LINES,
            onPlainTap: (): void => this.onOpenReplies()
          })
        }.width('100%').alignItems(HorizontalAlign.Start)
      }, (reply: WeiboComment): string => reply.id)
      Button($r('app.string.action_view_all_replies', Math.max(this.comment.replyCount, this.comment.replies.length)))
        .fontSize($r('app.float.type_body_size'))
        .labelStyle({ maxLines: 2 })
        .type(ButtonType.Normal)
        .buttonStyle(ButtonStyleMode.TEXTUAL)
        .fontColor(ThemeColorController.brand())
        .constraintSize({ minHeight: $r('app.float.control_min_height') })
        .borderRadius($r('app.float.radius_control'))
        .onClick((): void => this.onOpenReplies())
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding($r('app.float.list_card_padding'))
    .backgroundColor($r('app.color.hm_search_background'))
    .borderRadius($r('app.float.radius_list_card'))
  }

  build() {
    Row({ space: $r('app.float.avatar_text_gap') }) {
      Image(this.comment.user.avatarUrl.length > 0 ? this.comment.user.avatarUrl :
        $r('app.media.social_avatar_placeholder'))
        .width($r('app.float.avatar_comment_size'))
        .height($r('app.float.avatar_comment_size'))
        .borderRadius('50%')
        .objectFit(ImageFit.Cover)
        .onClick((): void => this.openUser(this.comment.user))
      Column({ space: $r('app.float.label_gap') }) {
        Row({ space: $r('app.float.icon_text_gap') }) {
          Text(this.comment.user.name)
            .attributeModifier(new AppTextStyle(AppTextRole.BODY))
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.hm_text_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
            .onClick((): void => this.openUser(this.comment.user))
          Button() {
            AppIcon({ icon: AppIconName.MORE, iconSize: $r('app.float.icon_primary_size'), tint: $r('app.color.hm_text_secondary') })
          }
          .buttonStyle(ButtonStyleMode.TEXTUAL)
          .width($r('app.float.icon_button_size'))
          .constraintSize({ minHeight: $r('app.float.control_min_height') })
          .accessibilityText($r('app.string.action_more'))
          .bindMenu(this.commentMenu(), MaterialController.menuOptions(appSettings.immersiveOn))
        }.width('100%')
        SocialRichText({
          text: this.comment.text,
          entities: this.comment.textEntities,
          brandColor: ThemeColorController.brand(),
          navPathStack: this.navPathStack,
          onNavigate: (action: () => void): void => this.onNavigate(action)
        })
        Text(PostDateFormatter.text(this.comment.createdAt))
          .attributeModifier(new AppTextStyle(AppTextRole.METADATA))
          .fontColor($r('app.color.hm_text_secondary'))
        if (this.showPreview && (this.comment.replyCount > 0 || this.comment.replies.length > 0)) {
          this.preview()
        }
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .padding({ top: $r('app.float.list_card_padding'), bottom: $r('app.float.list_card_padding') })
    .alignItems(VerticalAlign.Top)
    .bindContextMenu(this.commentMenu(), ResponseType.LongPress)
  }
}
