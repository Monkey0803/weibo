import { WeiboWriteOperation, WriteVerificationSnapshot } from '../service/WriteOperationGuard';
import { appTypographyMetrics } from '../common/styles/AppTypographyMetrics';
import { presentUnknownWrite } from '../service/WriteVerificationPresenter';
import { AppCardStyle, AppCardRole } from '../common/styles/AppVisualStyles';
import { AppTextStyle, AppTextRole } from '../common/styles/AppVisualStyles';
import {
  ApiFailureKind,
  ImagePreviewRouteParam,
  PostRouteParam,
  RepostListRouteParam,
  Result,
  UserRouteParam,
  WeiboMediaKind,
  WeiboPost
} from '../model/WeiboModels';
import { RouterConstants } from '../common/constants/RouterConstants';
import { CardGlowIntensity, CardGlowPalette } from '../common/constants/SettingsConstants';
import { appSettings } from '../model/AppSettings';
import { authViewModel } from '../viewmodel/AuthViewModel';
import { postInteractionViewModel } from '../viewmodel/PostInteractionViewModel';
import { notificationService } from '../service/NotificationService';
import { MaterialController } from '../service/MaterialController';
import { ThemeColorController } from '../service/ThemeColorController';
import { PostDateDisplay, PostDateFormatter, PostDateKind } from '../service/PostDateFormatter';
import { WeiboMediaGrid } from './WeiboMediaGrid';
import { WeiboMediaTile } from './WeiboMediaTile';
import { WeiboLiveCard } from './WeiboLiveCard';
import { common } from '@kit.AbilityKit';
import { MenuItemSpec, MenuSpec } from '../common/components/MenuSpec';
import { AppMenu } from '../common/components/AppMenu';
import { AppVideoPlayer } from '../common/components/AppVideoPlayer';
import { contentActionService } from '../service/ContentActionService';
import { SocialRichText } from '../common/components/SocialRichText';
import { socialEntityInteractionGuard } from '../service/SocialEntityInteractionGuard';
import { AdaptiveLayoutMetrics } from '../service/AdaptiveLayoutMetrics';
import { deviceService } from '../service/DeviceService';
import { SocialCountFormatter } from '../service/SocialCountFormatter';

@ComponentV2
export struct WeiboPostCard {
  @Param post: WeiboPost = new WeiboPost();
  @Param navPathStack: NavPathStack = new NavPathStack();
  @Param expanded: boolean = false;
  @Param showMetrics: boolean = true;
  @Param scrolling: boolean = false;
  @Event onCommentRequested: () => void = (): void => {};
  @Local repostEditorVisible: boolean = false;
  @Local repostText: string = '';
  private suppressNextCardClick: boolean = false;

  @Local mediaWidthVp: number = 0;

  private adaptiveSingleImageHeight(): Length {
    const resource: Resource = $r('app.float.media_single_height');
    try {
      const context: common.Context = this.getUIContext().getHostContext() as common.Context;
      const cap: number = AdaptiveLayoutMetrics.singleImageHeight(this.getUIContext().px2vp(context.resourceManager.getNumber(resource.id)),
        deviceService.windowHeightVp);
      const picture = this.post.media.pictures[0];
      if (picture !== undefined && picture.pixelWidth > 0 && picture.pixelHeight > 0 && this.mediaWidthVp > 0) {
        const minimum: number = this.getUIContext().px2vp(context.resourceManager.getNumber($r('app.float.media_grid_row_height').id));
        return Math.max(Math.min(minimum, cap), Math.min(cap, this.mediaWidthVp * picture.pixelHeight / picture.pixelWidth));
      }
      return cap;
    } catch (_err) {
      return resource;
    }
  }

  aboutToAppear(): void {
    postInteractionViewModel.remember(this.post);
  }

  private openPost(focusComments: boolean = false): void {
    if (this.suppressNextCardClick || socialEntityInteractionGuard.blocked()) {
      return;
    }
    if (this.expanded) {
      if (focusComments) {
        this.onCommentRequested();
      }
      return;
    }
    this.navPathStack.pushPath(new NavPathInfo(RouterConstants.PAGE_DETAIL,
      new PostRouteParam(this.post, focusComments)));
  }

  private openRepost(): void {
    if (this.suppressNextCardClick || socialEntityInteractionGuard.blocked()) {
      return;
    }
    const repost: WeiboPost | undefined = this.post.repost;
    if (repost === undefined || repost.id.length === 0) {
      return;
    }
    this.navPathStack.pushPath(new NavPathInfo(RouterConstants.PAGE_DETAIL, new PostRouteParam(repost)));
  }

  private openUser(): void {
    this.navPathStack.pushPath(new NavPathInfo(RouterConstants.PAGE_PROFILE,
      new UserRouteParam(this.post.user.id, this.post.user.name)));
  }

  private openReposts(): void {
    this.navPathStack.pushPath(new NavPathInfo(RouterConstants.PAGE_REPOST_LIST,
      new RepostListRouteParam(this.post.id)));
  }

  private openImage(imageIndex: number): void {
    this.navPathStack.pushPath(new NavPathInfo(RouterConstants.PAGE_IMAGE_PREVIEW,
      new ImagePreviewRouteParam(this.post.media.imageUrls, imageIndex, this.post.media.pictures)));
  }

  private async openLive(): Promise<void> {
    this.suppressNextCardClick = true;
    setTimeout((): void => {
      this.suppressNextCardClick = false;
    }, 0);
    if (!await contentActionService.openLink(this.hostContext(), contentActionService.liveUrl(this.post))) {
      notificationService.showError(this.getUIContext(), $r('app.string.notice_open_failed'));
    }
  }

  private hostContext(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  private notifyCopy(success: boolean): void {
    if (success) {
      notificationService.showSuccess(this.getUIContext(), $r('app.string.notice_copied'));
    } else {
      notificationService.showError(this.getUIContext(), $r('app.string.notice_copy_failed'));
    }
  }

  private async copyPostText(): Promise<void> {
    this.notifyCopy(await contentActionService.copy(this.post.text));
  }

  private async copyPostLink(): Promise<void> {
    this.notifyCopy(await contentActionService.copy(contentActionService.postUrl(this.post)));
  }

  private async sharePost(): Promise<void> {
    const success: boolean = await contentActionService.shareText(this.hostContext(), this.post.user.name,
      contentActionService.postShareText(this.post));
    if (!success) {
      notificationService.showError(this.getUIContext(), $r('app.string.notice_share_failed'));
    }
  }

  private postMenuSpec(): MenuSpec {
    const items: MenuItemSpec[] = [];
    if (!this.expanded) {
      items.push(new MenuItemSpec('detail', $r('app.string.action_view_detail'), () => this.openPost()));
    }
    items.push(new MenuItemSpec('author', $r('app.string.action_view_author'), () => this.openUser()));
    items.push(new MenuItemSpec('copy-text', $r('app.string.action_copy_text'), () => this.copyPostText()));
    items.push(new MenuItemSpec('copy-link', $r('app.string.action_copy_link'), () => this.copyPostLink())
      .withEnabled(contentActionService.postUrl(this.post).length > 0));
    items.push(new MenuItemSpec('share', $r('app.string.action_share'), () => this.sharePost()));
    if (authViewModel.loggedIn) {
      items.push(new MenuItemSpec('favorite', postInteractionViewModel.favorited(this.post) ?
        $r('app.string.action_unfavorite') : $r('app.string.action_favorite'), () => this.toggleFavorite()));
    }
    if (authViewModel.userId.length > 0 && authViewModel.userId === this.post.user.id) {
      items.push(new MenuItemSpec('delete', $r('app.string.action_delete_post'), () => this.confirmDelete()));
    }
    return MenuSpec.fromItems(items);
  }

  @Builder
  PostMenu() {
    AppMenu(this.postMenuSpec());
  }

  private glowColor(): ResourceColor {
    if (appSettings.cardGlowPalette === CardGlowPalette.COOL) {
      return $r('app.color.hm_card_glow_cool');
    }
    if (appSettings.cardGlowPalette === CardGlowPalette.WARM) {
      return $r('app.color.hm_card_glow_warm');
    }
    return ThemeColorController.glow();
  }

  private glowRadius(): Resource {
    if (appSettings.cardGlowIntensity === CardGlowIntensity.VIVID) {
      return $r('app.float.card_glow_radius_vivid');
    }
    if (appSettings.cardGlowIntensity === CardGlowIntensity.STANDARD) {
      return $r('app.float.card_glow_radius_standard');
    }
    return $r('app.float.card_glow_radius_soft');
  }

  private createdAtText(): ResourceStr {
    const display: PostDateDisplay = this.expanded ? PostDateFormatter.full(this.post.createdAt) :
      PostDateFormatter.friendly(this.post.createdAt);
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
    if (display.kind === PostDateKind.FULL) {
      return $r('app.string.post_date_full', display.first, display.second, display.third,
        display.fourth, display.fifth);
    }
    return display.raw;
  }

  private repostMenu(): MenuElement[] {
    const immediate: MenuElement = {
      value: $r('app.string.action_repost_now'),
      action: () => this.submitRepost('')
    };
    const edit: MenuElement = {
      value: $r('app.string.action_repost_edit'),
      action: () => this.repostEditorVisible = true
    };
    const list: MenuElement = {
      value: $r('app.string.action_view_reposts'),
      action: () => this.openReposts()
    };
    return [immediate, edit, list];
  }

  private requireLogin(): boolean {
    if (authViewModel.loggedIn) {
      return true;
    }
    this.navPathStack.pushPath(new NavPathInfo(RouterConstants.PAGE_LOGIN, ''));
    return false;
  }

  private async toggleLike(): Promise<void> {
    if (!this.requireLogin()) {
      return;
    }
    const result: Result<boolean> = await postInteractionViewModel.toggleLike(this.post);
    if (presentUnknownWrite(this.getUIContext(), result, (): boolean => true,
      (operation: WeiboWriteOperation, snapshot: WriteVerificationSnapshot): void => {
        if (operation.target === this.post.id) { postInteractionViewModel.syncVerified(this.post, snapshot); }
      })) {
      return;
    }
    if (!result.success) {
      if (result.authRequired) {
        notificationService.showError(this.getUIContext(), $r('app.string.error_login_expired'));
      } else if (result.failureKind === ApiFailureKind.NETWORK) {
        notificationService.showError(this.getUIContext(), $r('app.string.mutation_result_unknown'));
      } else if (result.message.length > 0) {
        notificationService.showError(this.getUIContext(), result.message);
      } else {
        notificationService.showError(this.getUIContext(), $r('app.string.mutation_failed'));
      }
    }
  }

  private async submitRepost(content: string): Promise<void> {
    if (!this.requireLogin()) {
      return;
    }
    const result: Result<boolean> = await postInteractionViewModel.repostResult(this.post, content);
    if (presentUnknownWrite(this.getUIContext(), result, (): boolean => true,
      (operation: WeiboWriteOperation, snapshot: WriteVerificationSnapshot): void => {
        if (operation.target === this.post.id) { postInteractionViewModel.syncVerified(this.post, snapshot); }
        if (operation.kind === 'repost' && operation.target === this.post.id &&
          operation.content === this.repostText.trim()) { this.repostText = ''; this.repostEditorVisible = false; }
      })) {
      return;
    }
    if (result.success) {
      this.repostText = '';
      this.repostEditorVisible = false;
      notificationService.showSuccess(this.getUIContext(), $r('app.string.repost_sent'));
    } else {
      notificationService.showError(this.getUIContext(), $r('app.string.mutation_failed'));
    }
  }

  private async toggleFavorite(): Promise<void> {
    if (!this.requireLogin()) {
      return;
    }
    const result: Result<boolean> = await postInteractionViewModel.toggleFavorite(this.post);
    if (presentUnknownWrite(this.getUIContext(), result, (): boolean => true,
      (operation: WeiboWriteOperation, snapshot: WriteVerificationSnapshot): void => {
        if (operation.target === this.post.id) { postInteractionViewModel.syncVerified(this.post, snapshot); }
      })) {
      return;
    }
    if (result.success) {
      notificationService.showSuccess(this.getUIContext(), postInteractionViewModel.favorited(this.post) ?
        $r('app.string.favorite_success') : $r('app.string.unfavorite_success'));
    } else {
      notificationService.showError(this.getUIContext(), $r('app.string.mutation_failed'));
    }
  }

  private confirmDelete(): void {
    this.getUIContext().showAlertDialog({
      title: $r('app.string.delete_post_title'),
      message: $r('app.string.delete_post_message'),
      primaryButton: { value: $r('app.string.action_cancel'), action: () => {} },
      secondaryButton: { value: $r('app.string.action_delete_post'), action: () => { this.deletePost(); } }
    });
  }

  private async deletePost(): Promise<void> {
    const result: Result<boolean> = await postInteractionViewModel.deletePost(this.post);
    if (presentUnknownWrite(this.getUIContext(), result, (): boolean => true,
      (operation: WeiboWriteOperation, snapshot: WriteVerificationSnapshot): void => {
        if (operation.target === this.post.id) { postInteractionViewModel.syncVerified(this.post, snapshot); }
      })) {
      return;
    }
    if (result.success) {
      notificationService.showSuccess(this.getUIContext(), $r('app.string.delete_post_success'));
    } else {
      notificationService.showError(this.getUIContext(), $r('app.string.mutation_failed'));
    }
  }

  private canSendEditedRepost(): boolean {
    return this.repostText.trim().length > 0 && !postInteractionViewModel.pending(this.post.id);
  }

  private submitEditedRepost(): void {
    if (this.canSendEditedRepost()) {
      this.submitRepost(this.repostText);
    }
  }

  @Builder
  userHeader() {
    Row({ space: $r('app.float.space_12') }) {
      Image(this.post.user.avatarUrl)
        .width($r('app.float.avatar_list_size'))
        .height($r('app.float.avatar_list_size'))
        .borderRadius('50%')
        .objectFit(ImageFit.Cover)
      Column({ space: $r('app.float.space_4') }) {
        Text(this.post.user.name)
          .attributeModifier(new AppTextStyle(AppTextRole.BODY))
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.hm_text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Row({ space: $r('app.float.space_8') }) {
          Text(this.createdAtText())
            .attributeModifier(new AppTextStyle(AppTextRole.METADATA))
            .fontColor($r('app.color.hm_text_secondary'))
            .maxLines(1)
          if (this.post.source.length > 0) {
            Text(this.post.source)
              .attributeModifier(new AppTextStyle(AppTextRole.METADATA))
              .fontColor($r('app.color.hm_text_secondary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      Button() {
        SymbolGlyph($r('sys.symbol.ellipsis_circle'))
          .fontSize($r('app.float.icon_disclosure_size'))
          .fontColor([$r('app.color.hm_text_secondary')])
      }
      .buttonStyle(ButtonStyleMode.TEXTUAL)
      .width($r('app.float.control_min_height'))
      .constraintSize({ minHeight: $r('app.float.control_min_height') })
      .accessibilityText($r('app.string.action_more'))
      .bindMenu(this.PostMenu(), MaterialController.menuOptions(appSettings.immersiveOn))
      .onTouch((event: TouchEvent) => {
        if (event.type === TouchType.Up) {
          event.stopPropagation();
        }
      })
    }
    .width('100%')
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Up) {
        event.stopPropagation();
      }
    })
    .onClick(() => this.openUser())
  }

  @Builder
  videoContent() {
    AppVideoPlayer({
      videoUrl: this.post.media.videoUrl,
      videoId: this.post.media.videoId,
      videoPostId: this.post.media.videoPostId || this.post.id,
      posterUrl: this.post.media.videoPosterUrl,
      playerHeight: $r('app.float.media_single_height'),
      playerRadius: $r('app.float.radius_media'),
      coordinateInlinePlayback: true,
      pauseWhenHidden: true
    })
  }

  @Builder
  imageContent() {
    if (this.post.media.imageUrls.length === 1) {
      WeiboMediaTile({
        imageUrl: this.post.media.imageUrls[0],
        picture: this.post.media.pictures[0],
        imageIndex: 0,
        onOpen: (imageIndex: number) => this.openImage(imageIndex)
      })
        .height(this.adaptiveSingleImageHeight())
        .onAreaChange((_old: Area, area: Area): void => { this.mediaWidthVp = Number(area.width); })
    } else if (this.post.media.imageUrls.length === 2) {
      Row({ space: $r('app.float.media_grid_gap') }) {
        WeiboMediaTile({
          imageUrl: this.post.media.imageUrls[0],
        picture: this.post.media.pictures[0],
          imageIndex: 0,
          onOpen: (imageIndex: number) => this.openImage(imageIndex)
        }).layoutWeight(1)
        WeiboMediaTile({
          imageUrl: this.post.media.imageUrls[1],
        picture: this.post.media.pictures[1],
          imageIndex: 1,
          onOpen: (imageIndex: number) => this.openImage(imageIndex)
        }).layoutWeight(1)
      }
      .width('100%')
      .height($r('app.float.media_double_height'))
    } else if (this.post.media.imageUrls.length <= 3) {
      WeiboMediaGrid({
        imageUrls: this.post.media.imageUrls,
        pictures: this.post.media.pictures,
        gridHeight: $r('app.float.media_grid_row_height'),
        onOpen: (imageIndex: number) => this.openImage(imageIndex)
      })
    } else if (this.post.media.imageUrls.length <= 6) {
      WeiboMediaGrid({
        imageUrls: this.post.media.imageUrls,
        pictures: this.post.media.pictures,
        gridHeight: $r('app.float.media_grid_two_rows_height'),
        onOpen: (imageIndex: number) => this.openImage(imageIndex)
      })
    } else {
      WeiboMediaGrid({
        imageUrls: this.post.media.imageUrls,
        pictures: this.post.media.pictures,
        gridHeight: $r('app.float.media_grid_three_rows_height'),
        onOpen: (imageIndex: number) => this.openImage(imageIndex)
      })
    }
  }

  @Builder
  mediaContent() {
    if (this.post.media.kind === WeiboMediaKind.LIVE) {
      WeiboLiveCard({
        posterUrl: this.post.media.videoPosterUrl,
        title: this.post.media.pageTitle,
        state: this.post.media.liveState,
        onOpen: () => this.openLive()
      })
    } else if (this.post.media.videoUrl.length > 0) {
      this.videoContent()
    } else if (this.post.media.imageUrls.length > 0) {
      this.imageContent()
    }
  }

  @Builder
  repostContent() {
    if (this.post.repost) {
      Column({ space: $r('app.float.space_8') }) {
        Text($r('app.string.post_repost_author', this.post.repost.user.name))
          .attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
          .fontWeight(FontWeight.Medium)
          .fontColor(ThemeColorController.brand())
          .width('100%')
        if (this.expanded) {
          SocialRichText({
            text: this.post.repost.text,
            entities: this.post.repost.textEntities,
            fontSize: $r('app.float.type_secondary_size'),
          lineHeight: $r('app.float.type_secondary_line_height'),
            fontColor: $r('app.color.hm_text_secondary'),
            brandColor: ThemeColorController.brand(),
            navPathStack: this.navPathStack,
            onPlainTap: () => this.openRepost()
          })
        } else {
          SocialRichText({
            text: this.post.repost.text,
            entities: this.post.repost.textEntities,
            fontSize: $r('app.float.type_secondary_size'),
          lineHeight: $r('app.float.type_secondary_line_height'),
            fontColor: $r('app.color.hm_text_secondary'),
            maxLines: 3,
            brandColor: ThemeColorController.brand(),
            navPathStack: this.navPathStack,
            onPlainTap: () => this.openRepost()
          })
        }
      }
      .width('100%')
      .padding($r('app.float.space_12'))
      .backgroundColor(ThemeColorController.soft())
      .borderRadius($r('app.float.radius_media'))
      .onTouch((event: TouchEvent) => {
        if (event.type === TouchType.Up) {
          event.stopPropagation();
        }
      })
      .onClick(() => this.openRepost())
    }
  }

  @Builder
  metricItem(symbol: Resource, label: ResourceStr, active: boolean) {
    Row({ space: $r('app.float.space_4') }) {
      if (active) {
        SymbolGlyph(symbol)
          .fontSize($r('app.float.icon_disclosure_size'))
          .fontColor([ThemeColorController.brand()])
          .flexShrink(0)
        Text(label)
          .attributeModifier(new AppTextStyle(AppTextRole.METADATA))
          .fontColor(ThemeColorController.brand())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      } else {
        SymbolGlyph(symbol)
          .fontSize($r('app.float.icon_disclosure_size'))
          .fontColor([$r('app.color.hm_text_secondary')])
          .flexShrink(0)
        Text(label)
          .attributeModifier(new AppTextStyle(AppTextRole.METADATA))
          .fontColor($r('app.color.hm_text_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
    }
    .constraintSize({ minWidth: 0 })
  }

  @Builder
  repostEditor() {
    if (this.repostEditorVisible) {
      Column({ space: $r('app.float.space_8') }) {
        Stack({ alignContent: Alignment.TopEnd }) {
          TextArea({ text: this.repostText, placeholder: $r('app.string.repost_hint') })
            .onChange((value: string) => this.repostText = value)
            .maxLines(4, { overflowMode: MaxLinesMode.SCROLL })
            .fontSize($r('app.float.type_body_size')).lineHeight($r('app.float.type_body_line_height'))
            .placeholderFont({ size: $r('app.float.type_secondary_size') })
            .padding({ left: $r('app.float.space_12'), right: $r('app.float.control_min_height'),
              top: $r('app.float.space_8'), bottom: $r('app.float.space_8') })
            .constraintSize({ minHeight: appTypographyMetrics.inputMinHeight(this.getUIContext(), $r('app.float.space_8')) })
            .width('100%')
            .backgroundColor($r('app.color.hm_search_background'))
            .borderRadius($r('app.float.radius_media'))
          if (this.repostText.length > 0) {
            Button() {
              SymbolGlyph($r('sys.symbol.xmark_circle_fill'))
                .fontSize($r('app.float.icon_disclosure_size'))
                .fontColor([$r('app.color.hm_text_secondary')])
            }
            .buttonStyle(ButtonStyleMode.TEXTUAL)
            .backgroundColor(Color.Transparent)
            .width($r('app.float.control_min_height'))
            .constraintSize({ minHeight: $r('app.float.control_min_height') })
            .accessibilityText($r('app.string.action_clear_repost'))
            .onClick(() => this.repostText = '')
          }
        }
        .width('100%')
        Row({ space: $r('app.float.space_8') }) {
          Blank()
          Button() {
            SymbolGlyph($r('sys.symbol.xmark'))
              .fontSize($r('app.float.icon_disclosure_size'))
              .fontColor([$r('app.color.hm_text_secondary')])
          }
            .buttonStyle(ButtonStyleMode.TEXTUAL)
            .backgroundColor(Color.Transparent)
            .width($r('app.float.control_min_height'))
            .constraintSize({ minHeight: $r('app.float.control_min_height') })
            .accessibilityText($r('app.string.action_cancel'))
            .onClick(() => {
              this.repostEditorVisible = false;
              this.repostText = '';
            })
          Button() {
            SymbolGlyph($r('sys.symbol.paperplane_fill'))
              .fontSize($r('app.float.icon_disclosure_size'))
              .fontColor([this.canSendEditedRepost()
                ? ThemeColorController.brand() : $r('app.color.hm_text_secondary')])
          }
            .buttonStyle(ButtonStyleMode.TEXTUAL)
            .backgroundColor(Color.Transparent)
            .width($r('app.float.control_min_height'))
            .constraintSize({ minHeight: $r('app.float.control_min_height') })
            .enabled(this.canSendEditedRepost())
            .accessibilityText($r('app.string.action_repost_send'))
            .onClick(() => this.submitEditedRepost())
        }
        .width('100%')
      }
      .width('100%')
      .padding($r('app.float.space_12'))
      .backgroundColor($r('app.color.hm_card_background'))
      .borderRadius($r('app.float.radius_media'))
      .onTouch((event: TouchEvent) => {
        if (event.type === TouchType.Up) {
          event.stopPropagation();
        }
      })
    }
  }

  @Builder
  metrics() {
    Row() {
      Button() {
        this.metricItem($r('sys.symbol.repeat'),
          $r('app.string.post_reposts_compact', SocialCountFormatter.format(
            postInteractionViewModel.repostsCount(this.post), appSettings.languageMode)), false)
      }
      .buttonStyle(ButtonStyleMode.TEXTUAL)
      .layoutWeight(1)
      .constraintSize({ minWidth: 0 })
      .enabled(!postInteractionViewModel.pending(this.post.id))
      .accessibilityText($r('app.string.post_repost_accessibility',
        postInteractionViewModel.repostsCount(this.post)))
      .bindMenu(this.repostMenu(), MaterialController.menuOptions(appSettings.immersiveOn))
      .onTouch((event: TouchEvent) => {
        if (event.type === TouchType.Up) {
          event.stopPropagation();
        }
      })
      .constraintSize({ minHeight: $r('app.float.control_min_height') })
      Button() {
        this.metricItem($r('sys.symbol.ellipsis_bubble'),
          $r('app.string.post_comments_compact', SocialCountFormatter.format(
            postInteractionViewModel.commentsCount(this.post), appSettings.languageMode)), false)
      }
      .buttonStyle(ButtonStyleMode.TEXTUAL)
      .layoutWeight(1)
      .constraintSize({ minWidth: 0 })
      .accessibilityText($r('app.string.post_comments', postInteractionViewModel.commentsCount(this.post)))
      .onTouch((event: TouchEvent) => {
        if (event.type === TouchType.Up) {
          event.stopPropagation();
        }
      })
      .onClick(() => this.openPost(true))
      .constraintSize({ minHeight: $r('app.float.control_min_height') })
      Button() {
        if (postInteractionViewModel.liked(this.post)) {
          this.metricItem($r('sys.symbol.heart_fill'),
            $r('app.string.post_likes_compact', SocialCountFormatter.format(
              postInteractionViewModel.likesCount(this.post), appSettings.languageMode)), true)
        } else {
          this.metricItem($r('sys.symbol.heart'),
            $r('app.string.post_likes_compact', SocialCountFormatter.format(
              postInteractionViewModel.likesCount(this.post), appSettings.languageMode)), false)
        }
      }
      .buttonStyle(ButtonStyleMode.TEXTUAL)
      .layoutWeight(1)
      .constraintSize({ minWidth: 0 })
      .enabled(!postInteractionViewModel.pending(this.post.id))
      .accessibilityText(postInteractionViewModel.liked(this.post)
        ? $r('app.string.post_unlike_accessibility', postInteractionViewModel.likesCount(this.post))
        : $r('app.string.post_like_accessibility', postInteractionViewModel.likesCount(this.post)))
      .onTouch((event: TouchEvent) => {
        if (event.type === TouchType.Up) {
          event.stopPropagation();
        }
      })
      .onClick(() => this.toggleLike())
      .constraintSize({ minHeight: $r('app.float.control_min_height') })
    }
    .width('100%')
    .justifyContent(FlexAlign.SpaceBetween)
  }

  @Builder
  bodyText() {
    if (this.expanded) {
      SocialRichText({
        text: this.post.text,
        entities: this.post.textEntities,
        brandColor: ThemeColorController.brand(),
        navPathStack: this.navPathStack,
        onPlainTap: () => this.openPost()
      })
    } else {
      SocialRichText({
        text: this.post.text,
        entities: this.post.textEntities,
        maxLines: 4,
        brandColor: ThemeColorController.brand(),
        navPathStack: this.navPathStack,
        onPlainTap: () => this.openPost()
      })
      if (this.post.isLongText || this.post.text.length > 120) {
        Text($r('app.string.post_read_more'))
          .attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
          .fontColor(ThemeColorController.brand())
      }
    }
  }

  build() {
    if (!postInteractionViewModel.deleted(this.post)) {
      Stack() {
      Column({ space: $r('app.float.space_12') }) {
        this.userHeader()
        this.bodyText()
        this.mediaContent()
        this.repostContent()
        this.repostEditor()
        if (this.expanded && this.post.fullTextUnavailable) {
          Text($r('app.string.post_full_text_unavailable'))
            .attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
            .fontColor($r('app.color.hm_error'))
            .width('100%')
        }
        if (this.showMetrics) {
          Divider().color($r('app.color.hm_divider'))
          this.metrics()
        }
      }
      .width('100%')
      .attributeModifier(new AppCardStyle(AppCardRole.CONTENT))
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .backgroundColor(appSettings.cardGlowEnabled
      ? $r('app.color.hm_card_glass') : $r('app.color.hm_card_background'))
    .backdropBlur(appSettings.cardGlowEnabled ? BlurStyle.COMPONENT_ULTRA_THIN : 0)
    .shadow({
      radius: appSettings.cardGlowEnabled ? this.glowRadius() : 0,
      color: appSettings.cardGlowEnabled ? this.glowColor() : Color.Transparent,
      offsetX: 0,
      offsetY: $r('app.float.card_glow_shadow_offset')
    })
    .borderRadius($r('app.float.radius_content_card'))
    .bindContextMenu(this.PostMenu(), ResponseType.LongPress)
      .onClick(() => this.openPost())
    }
  }
}
