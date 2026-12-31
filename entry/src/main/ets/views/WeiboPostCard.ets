import { AdaptiveLayoutMetrics } from '../service/AdaptiveLayoutMetrics';
import { PostMediaContent } from './PostMediaContent';
import { readingStore } from '../service/ReadingStore';
import { PostBodyText } from './PostBodyText';
import { EmotionTextEditor } from '../common/components/EmotionTextEditor';
import { AppIconName } from '../common/constants/AppIconName';
import { AppIcon } from '../common/components/AppIcon';
import { WeiboWriteOperation, WriteVerificationSnapshot } from '../service/WriteOperationGuard';
import { appTypographyMetrics } from '../common/styles/AppTypographyMetrics';
import { presentUnknownWrite } from '../service/WriteVerificationPresenter';
import { AppCardStyle, AppCardRole } from '../common/styles/AppVisualStyles';
import { AppTextStyle, AppTextRole } from '../common/styles/AppVisualStyles';
import { ImagePreviewRouteParam, PostRouteParam, RepostListRouteParam, Result, UserRouteParam, WeiboMediaKind, WeiboPost } from '../model/WeiboModels';
import { RouterConstants } from '../common/constants/RouterConstants';
import { CardGlowIntensity, CardGlowPalette } from '../common/constants/SettingsConstants';
import { appSettings } from '../model/AppSettings';
import { authViewModel } from '../viewmodel/AuthViewModel';
import { postInteractionViewModel } from '../viewmodel/PostInteractionViewModel';
import { FailurePresentation } from '../service/FailurePresentation';
import { notificationService } from '../service/NotificationService';
import { MaterialController } from '../service/MaterialController';
import { ThemeColorController } from '../service/ThemeColorController';
import { PostDateFormatter } from '../service/PostDateFormatter';
import { common } from '@kit.AbilityKit';
import { MenuItemSpec, MenuSpec } from '../common/components/MenuSpec';
import { AppMenu } from '../common/components/AppMenu';
import { contentActionService } from '../service/ContentActionService';
import { SocialRichText } from '../common/components/SocialRichText';
import { socialEntityInteractionGuard } from '../service/SocialEntityInteractionGuard';
import { SocialCountFormatter } from '../service/SocialCountFormatter';
import { scrollActivity } from '../service/ScrollActivityState';

@ReusableV2
@ComponentV2
export struct WeiboPostCard {
  @Param post: WeiboPost = new WeiboPost();
  @Param navPathStack: NavPathStack = new NavPathStack();
  @Param expanded: boolean = false;
  @Param showMetrics: boolean = true;
  @Event onCommentRequested: () => void = (): void => {};
  @Local metricSlots: number = 0;

  @Computed
  get narrowActions(): boolean {
    return AdaptiveLayoutMetrics.stackPostMetrics(this.metricSlots, appTypographyMetrics.fontScale);
  }

  @Local repostEditorVisible: boolean = false;
  @Local pendingLikeId: string = '';
  @Local pendingRepostId: string = '';
  @Local repostText: string = '';
  private suppressNextCardClick: boolean = false;
  aboutToAppear(): void {
    postInteractionViewModel.remember(this.post);
  }

  aboutToReuse(): void {
    this.suppressNextCardClick = false;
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

  private hideOnHome(rule: string, revision: number): void {
    if (revision !== readingStore.accountRevision) { return; }
    const ui = this.getUIContext();
    readingStore.addRule(rule);
    if (readingStore.failed) { notificationService.showError(ui, $r('app.string.reading_failed')); }
    else { notificationService.showSuccess(ui, $r('app.string.hidden_home')); }
  }

  private postMenuSpec(): MenuSpec {
    const revision = readingStore.accountRevision;
    const author = this.post.user.id;
    const source = this.post.source.trim();
    const items: MenuItemSpec[] = [];
    if (!this.expanded) {
      items.push(new MenuItemSpec('detail', $r('app.string.action_view_detail'), () => this.openPost()).withIcon(AppIconName.VIEW_POST));
    }
    items.push(new MenuItemSpec('author', $r('app.string.action_view_author'), () => this.openUser()).withIcon(AppIconName.VIEW_AUTHOR));
    items.push(new MenuItemSpec('copy-text', $r('app.string.action_copy_text'), () => this.copyPostText()).withIcon(AppIconName.COPY_TEXT));
    items.push(new MenuItemSpec('copy-link', $r('app.string.action_copy_link'), () => this.copyPostLink()).withIcon(AppIconName.COPY_LINK)
      .withEnabled(contentActionService.postUrl(this.post).length > 0));
    items.push(new MenuItemSpec('share', $r('app.string.action_share'), () => this.sharePost()).withIcon(AppIconName.SHARE));
    if (author && !readingStore.data.rules.includes('@' + author.toLowerCase())) {
      items.push(new MenuItemSpec('hide-author', $r('app.string.hide_author_home'),
        (): void => this.hideOnHome('@' + author, revision)));
    }
    if (source && !readingStore.data.rules.includes('#' + source.toLowerCase())) {
      items.push(new MenuItemSpec('hide-source', $r('app.string.hide_source_home'),
        (): void => this.hideOnHome('#' + source, revision)));
    }
    if (authViewModel.loggedIn) {
      if (author) {
        const toggle = (name: string): void => {
          if (revision !== readingStore.accountRevision || !authViewModel.loggedIn) { return; }
          readingStore.toggleFocus(author, name);
          if (readingStore.failed) { notificationService.showError(this.getUIContext(), $r('app.string.focus_failed')); }
        };
        items.push(new MenuItemSpec('focus', readingStore.data.focus.includes(author) ?
          $r('app.string.focus_remove') : $r('app.string.focus_add'), (): void => toggle('')).withIcon(AppIconName.PERSON));
        for (const group of readingStore.data.groups) {
          items.push(new MenuItemSpec('group-' + group.name, group.authors.includes(author) ?
            $r('app.string.group_remove', group.name) : $r('app.string.group_add', group.name),
            (): void => toggle(group.name)).withIcon(AppIconName.PERSON));
        }
      }
      items.push(new MenuItemSpec('favorite', postInteractionViewModel.favorited(this.post) ?
        $r('app.string.action_unfavorite') : $r('app.string.action_favorite'), () => this.toggleFavorite()).withIcon(AppIconName.FAVORITE));
    }
    if (authViewModel.userId.length > 0 && authViewModel.userId === this.post.user.id) {
      items.push(new MenuItemSpec('delete', $r('app.string.action_delete_post'), () => this.confirmDelete()).withIcon(AppIconName.DELETE));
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
    return PostDateFormatter.text(this.post.createdAt, this.expanded);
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
    const postId = this.post.id;
    this.pendingLikeId = postId;
    let result: Result<boolean>;
    try {
      result = await postInteractionViewModel.toggleLike(this.post);
    } finally {
      if (this.pendingLikeId === postId) { this.pendingLikeId = ''; }
    }
    if (this.post.id !== postId) { return; }
    if (presentUnknownWrite(this.getUIContext(), result, (): boolean => true,
      (operation: WeiboWriteOperation, snapshot: WriteVerificationSnapshot): void => {
        if (operation.target === this.post.id) { postInteractionViewModel.syncVerified(this.post, snapshot); }
      })) {
      return;
    }
    if (!result.success) {
      FailurePresentation.show(this.getUIContext(), result, (): void => {
        this.navPathStack.pushPath(new NavPathInfo(RouterConstants.PAGE_LOGIN, ''));
      });
    }
  }

  private async submitRepost(content: string): Promise<void> {
    if (!this.requireLogin()) {
      return;
    }
    const postId = this.post.id;
    this.pendingRepostId = postId;
    let result: Result<boolean>;
    try {
      result = await postInteractionViewModel.repostResult(this.post, content);
    } finally {
      if (this.pendingRepostId === postId) { this.pendingRepostId = ''; }
    }
    if (this.post.id !== postId) { return; }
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
      FailurePresentation.show(this.getUIContext(), result, (): void => {
        this.navPathStack.pushPath(new NavPathInfo(RouterConstants.PAGE_LOGIN, ''));
      });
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
      FailurePresentation.show(this.getUIContext(), result, (): void => {
        this.navPathStack.pushPath(new NavPathInfo(RouterConstants.PAGE_LOGIN, ''));
      });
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
      FailurePresentation.show(this.getUIContext(), result, (): void => {
        this.navPathStack.pushPath(new NavPathInfo(RouterConstants.PAGE_LOGIN, ''));
      });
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
        .flexShrink(0)
      Column({ space: $r('app.float.space_4') }) {
        Text(this.post.user.name)
          .attributeModifier(new AppTextStyle(AppTextRole.BODY))
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.hm_text_primary'))
          .maxLines(this.expanded ? undefined : 2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (appTypographyMetrics.fontScale > 1 || this.expanded) {
          Text(this.createdAtText())
            .attributeModifier(new AppTextStyle(AppTextRole.METADATA))
            .fontColor($r('app.color.hm_text_secondary'))
            .width('100%')
          if (this.post.source.length > 0) {
            Text(this.post.source)
              .attributeModifier(new AppTextStyle(AppTextRole.METADATA))
              .fontColor($r('app.color.hm_text_secondary'))
              .maxLines(this.expanded ? undefined : 2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
          }
        } else {
          Row({ space: $r('app.float.space_8') }) {
            Text(this.createdAtText())
              .attributeModifier(new AppTextStyle(AppTextRole.METADATA))
              .fontColor($r('app.color.hm_text_secondary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .flexShrink(0)
            if (this.post.source.length > 0) {
              Text(this.post.source)
                .attributeModifier(new AppTextStyle(AppTextRole.METADATA))
                .fontColor($r('app.color.hm_text_secondary'))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
            }
          }
          .width('100%')
        }
      }
      .layoutWeight(1)
      .constraintSize({ minWidth: 0 })
      .alignItems(HorizontalAlign.Start)
      Button() {
        AppIcon({ icon: AppIconName.MORE, iconSize: $r('app.float.icon_disclosure_size'), tint: $r('app.color.hm_text_secondary') })
      }
      .buttonStyle(ButtonStyleMode.TEXTUAL)
      .width($r('app.float.control_min_height'))
      .constraintSize({ minHeight: $r('app.float.control_min_height') })
      .flexShrink(0)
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

  private metricLabel(symbol: AppIconName, count: number): ResourceStr {
    const value = SocialCountFormatter.format(count, appSettings.languageMode);
    if (symbol === AppIconName.REPOST) { return $r('app.string.post_reposts_compact', value); }
    if (symbol === AppIconName.COMMENT) { return $r('app.string.post_comments_compact', value); }
    return $r('app.string.post_likes_compact', value);
  }

  @Builder
  metricItem(symbol: AppIconName, count: number, active: boolean) {
    if (this.narrowActions) {
      Column({ space: $r('app.float.space_4') }) {
        AppIcon({ icon: symbol, iconSize: $r('app.float.icon_disclosure_size'),
          tint: active ? ThemeColorController.brand() : $r('app.color.hm_text_secondary') })
        Text(SocialCountFormatter.format(count, appSettings.languageMode))
          .attributeModifier(new AppTextStyle(AppTextRole.METADATA))
          .fontColor(active ? ThemeColorController.brand() : $r('app.color.hm_text_secondary'))
          .fontFeature('tnum')
          .maxLines(1)
          .maxFontScale(1.5)
      }.constraintSize({ minWidth: 0 })
    } else {
      Row({ space: $r('app.float.space_4') }) {
        AppIcon({ icon: symbol, iconSize: $r('app.float.icon_disclosure_size'),
          tint: active ? ThemeColorController.brand() : $r('app.color.hm_text_secondary') }).flexShrink(0)
        Text(this.metricLabel(symbol, count))
          .attributeModifier(new AppTextStyle(AppTextRole.METADATA))
          .fontColor(active ? ThemeColorController.brand() : $r('app.color.hm_text_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }.constraintSize({ minWidth: 0 })
    }
  }

  @Builder
  repostEditor() {
    if (this.repostEditorVisible) {
      Column({ space: $r('app.float.space_8') }) {
        Stack({ alignContent: Alignment.TopEnd }) {
          EmotionTextEditor({ text: this.repostText, placeholder: $r('app.string.repost_hint'),
            onChange: (text: string): void => { this.repostText = text; } })
            .padding({ left: $r('app.float.space_12'), right: $r('app.float.control_min_height'),
              top: $r('app.float.space_8'), bottom: $r('app.float.space_8') })
            .constraintSize({ minHeight: appTypographyMetrics.inputMinHeight(this.getUIContext(), $r('app.float.space_8')) })
            .width('100%')
            .backgroundColor($r('app.color.hm_search_background'))
            .borderRadius($r('app.float.radius_media'))
          if (this.repostText.length > 0) {
            Button() {
              AppIcon({ icon: AppIconName.CLOSE_CIRCLE, iconSize: $r('app.float.icon_disclosure_size'), tint: $r('app.color.hm_text_secondary') })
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
            AppIcon({ icon: AppIconName.CLOSE, iconSize: $r('app.float.icon_disclosure_size'), tint: $r('app.color.hm_text_secondary') })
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
            if (this.pendingRepostId === this.post.id) {
              LoadingProgress().width($r('app.float.icon_disclosure_size')).height($r('app.float.icon_disclosure_size'))
            } else {
              AppIcon({ icon: AppIconName.SEND, iconSize: $r('app.float.icon_disclosure_size'), tint: this.canSendEditedRepost()
                  ? ThemeColorController.brand() : $r('app.color.hm_text_secondary') })
            }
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
        if (this.pendingRepostId === this.post.id) {
          LoadingProgress().width($r('app.float.icon_disclosure_size')).height($r('app.float.icon_disclosure_size'))
        } else {
          this.metricItem(AppIconName.REPOST, postInteractionViewModel.repostsCount(this.post), false)
        }
      }
      .buttonStyle(ButtonStyleMode.TEXTUAL)
      .padding(0)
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
        this.metricItem(AppIconName.COMMENT, postInteractionViewModel.commentsCount(this.post), false)
      }
      .buttonStyle(ButtonStyleMode.TEXTUAL)
      .padding(0)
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
        if (this.pendingLikeId === this.post.id) {
          LoadingProgress().width($r('app.float.icon_disclosure_size')).height($r('app.float.icon_disclosure_size'))
        } else {
          this.metricItem(AppIconName.HEART, postInteractionViewModel.likesCount(this.post),
            postInteractionViewModel.liked(this.post))
        }
      }
      .buttonStyle(ButtonStyleMode.TEXTUAL)
      .padding(0)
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
    .onAreaChange((before: Area, after: Area): void => {
      if (before.width === after.width) { return; }
      const ui = this.getUIContext();
      const context = ui.getHostContext();
      if (!context) { return; }
      const target = ui.px2vp(context.resourceManager.getNumber($r('app.float.control_min_height').id));
      if (target > 0) { this.metricSlots = Number(after.width) / target; }
    })
  }

  @Builder
  bodyText() {
    PostBodyText({ post: this.post, expanded: this.expanded, navPathStack: this.navPathStack,
      onOpen: (): void => this.openPost() })
  }

  build() {
    if (!postInteractionViewModel.deleted(this.post)) {
      Stack() {
      Column({ space: $r('app.float.space_12') }) {
        this.userHeader()
        this.bodyText()
        if (this.post.media.kind === WeiboMediaKind.LIVE || this.post.media.videoUrl.length > 0 ||
          this.post.media.imageUrls.length > 0) {
          PostMediaContent({ post: this.post, expanded: this.expanded,
            onImage: (index: number): void => this.openImage(index),
            onLive: (): void => { this.openLive(); } })
        }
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
    .backdropBlur(appSettings.cardGlowEnabled && !scrollActivity.active ? BlurStyle.COMPONENT_ULTRA_THIN : 0)
    .shadow({
      radius: appSettings.cardGlowEnabled && !scrollActivity.active ? this.glowRadius() : 0,
      color: appSettings.cardGlowEnabled && !scrollActivity.active ? this.glowColor() : Color.Transparent,
      offsetX: 0,
      offsetY: $r('app.float.card_glow_shadow_offset')
    })
    .borderRadius($r('app.float.radius_content_card'))
    .bindContextMenu(this.PostMenu(), ResponseType.LongPress)
      .onClick(() => this.openPost())
    }
  }
}
