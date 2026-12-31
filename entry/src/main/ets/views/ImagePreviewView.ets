import { AppIconName } from '../common/constants/AppIconName';
import { AppIcon } from '../common/components/AppIcon';
import { animatedImageService, AnimatedPreviewSession } from '../service/AnimatedImageService';
import { ImagePreviewStill, ImagePreviewItem } from './ImagePreviewItem';
import { ImageQualityPolicy } from '../service/ImageQualityPolicy';
import { imageFileCache } from '../service/ImageResources';
import { previewImageCache } from '../service/PreviewImageCache';
import { deviceService } from '../service/DeviceService';
import { MediaRequestCancellation } from '../service/MediaRequestCancellation';
import { AppTextStyle, AppTextRole } from '../common/styles/AppVisualStyles';
import { ImagePreviewRouteParam } from '../model/WeiboModels';
import { safeArea } from '../service/SafeAreaController';
import { common } from '@kit.AbilityKit';
import { AppMenu } from '../common/components/AppMenu';
import { MediaActionOverlay } from '../common/components/MediaActionOverlay';
import { MenuItemSpec, MenuSpec } from '../common/components/MenuSpec';
import { appSettings } from '../model/AppSettings';
import { contentActionService } from '../service/ContentActionService';
import {
  mediaActionService,
  MediaActionController,
  MediaActionKind,
  MediaActionResult
} from '../service/MediaActionService';
import { MaterialController } from '../service/MaterialController';
import { ThemeColorController } from '../service/ThemeColorController';
import { notificationService } from '../service/NotificationService';
import { HdsBarWidthRangeOptions, HdsTabs, HdsTabsFloatingStyle } from '@kit.UIDesignKit';

@ComponentV2
export struct ImagePreviewTitle {
  @Param routeParam: ImagePreviewRouteParam = new ImagePreviewRouteParam([], 0);
  @Param currentIndex: number = 0;
  @Param mediaActions: MediaActionController = new MediaActionController();

  private currentUrl(): string {
    return this.routeParam.imageUrls[this.currentIndex] ?? '';
  }

  private hostContext(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  private notifyResult(result: MediaActionResult, isShare: boolean = false): void {
    if (result.success) {
      if (!isShare) {
        notificationService.showSuccess(this.getUIContext(), $r('app.string.notice_media_saved'));
      }
    } else if (result.cancelled) {
      notificationService.showInfo(this.getUIContext(), $r('app.string.notice_media_cancelled'));
    } else {
      notificationService.showError(this.getUIContext(), isShare && result.message === 'share'
        ? $r('app.string.notice_share_failed') : $r('app.string.notice_media_failed'));
    }
  }

  private async saveImage(): Promise<void> {
    this.notifyResult(await mediaActionService.save(this.hostContext(), this.mediaActions,
      this.currentUrl(), MediaActionKind.IMAGE));
  }

  private async saveAll(): Promise<void> {
    const result = await mediaActionService.saveItems(this.hostContext(), this.mediaActions,
      this.routeParam.imageUrls, MediaActionKind.IMAGE);
    if (!result.success && result.saved > 0) {
      notificationService.showInfo(this.getUIContext(), $r('app.string.image_partial', result.saved));
    } else {
      this.notifyResult(result);
    }
  }

  private async shareImage(): Promise<void> {
    this.notifyResult(await mediaActionService.share(this.hostContext(), this.mediaActions,
      this.currentUrl(), MediaActionKind.IMAGE), true);
  }

  private async copyImageLink(): Promise<void> {
    const success: boolean = await contentActionService.copy(this.currentUrl());
    if (success) {
      notificationService.showSuccess(this.getUIContext(), $r('app.string.notice_copied'));
    } else {
      notificationService.showError(this.getUIContext(), $r('app.string.notice_copy_failed'));
    }
  }

  private async openImageLink(): Promise<void> {
    if (!await contentActionService.openLink(this.hostContext(), this.currentUrl())) {
      notificationService.showError(this.getUIContext(), $r('app.string.notice_open_failed'));
    }
  }

  private imageMenuSpec(): MenuSpec {
    const available: boolean = this.currentUrl().length > 0 && !this.mediaActions.busy();
    return MenuSpec.fromItems([
      new MenuItemSpec('save-image', $r('app.string.action_save_image'), () => this.saveImage()).withIcon(AppIconName.DOWNLOAD)
        .withEnabled(available),
      new MenuItemSpec('save-all', $r('app.string.image_save_all'), () => this.saveAll()).withIcon(AppIconName.DOWNLOAD)
        .withEnabled(available && this.routeParam.imageUrls.length > 1),
      new MenuItemSpec('share-image', $r('app.string.action_share_image'), () => this.shareImage()).withIcon(AppIconName.SHARE)
        .withEnabled(available),
      new MenuItemSpec('copy-image-link', $r('app.string.action_copy_link'), () => this.copyImageLink()).withIcon(AppIconName.COPY_LINK)
        .withEnabled(available),
      new MenuItemSpec('open-image-link', $r('app.string.action_open_browser'), () => this.openImageLink()).withIcon(AppIconName.OPEN_BROWSER)
        .withEnabled(available)
    ]);
  }

  @Builder
  ImageMenu() {
    AppMenu(this.imageMenuSpec());
  }

  build() {
    Row() {
      Blank().width($r('app.float.icon_button_size'))
      Blank()
      Text($r('app.string.image_preview_position', this.currentIndex + 1, this.routeParam.imageUrls.length))
        .attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
        .fontColor($r('sys.color.white'))
        .textShadow({ radius: $r('app.float.media_text_shadow_radius'),
          color: $r('app.color.hm_scrim'), offsetX: 0, offsetY: $r('app.float.stroke_width') })
      Blank()
      Button() {
        AppIcon({ icon: AppIconName.MORE, iconSize: $r('app.float.icon_disclosure_size'), tint: $r('sys.color.white') })
      }
      .width($r('app.float.icon_button_size'))
      .height($r('app.float.icon_button_size'))
      .buttonStyle(ButtonStyleMode.TEXTUAL)
      .backgroundColor(Color.Transparent)
      .accessibilityText($r('app.string.action_more'))
      .bindMenu(this.ImageMenu(), MaterialController.menuOptions(appSettings.immersiveOn))
      .constraintSize({ minHeight: $r('app.float.control_min_height') })
    }
    .width('100%')
    .padding({ left: $r('app.float.page_gutter'), right: $r('app.float.page_gutter') })
  }
}

@ComponentV2
export struct ImagePreviewView {
  @Param navPathStack: NavPathStack = new NavPathStack();
  @Param routeParam: ImagePreviewRouteParam = new ImagePreviewRouteParam([], 0);
  @Param controlsVisible: boolean = true;
  @Param mediaActions: MediaActionController = new MediaActionController();
  @Event onIndexChange: (index: number) => void = (_index: number): void => {};
  @Event onControlsVisibleChange: (visible: boolean) => void = (_visible: boolean): void => {};
  @Local currentIndex: number = 0;
  @Local previewActive: boolean = true;
  @Local interactionLocked: boolean = false;
  private previewSession: AnimatedPreviewSession | undefined = undefined;
  private prefetchToken: MediaRequestCancellation = new MediaRequestCancellation();
  private swiperController: SwiperController = new SwiperController();

  aboutToAppear(): void {
    if (this.previewSession === undefined) { this.previewSession = animatedImageService.beginPreview(); }
    this.currentIndex = this.routeParam.initialIndex;
    this.onIndexChange(this.currentIndex);
    this.onControlsVisibleChange(true);
    this.previewActive = true;
    this.prefetchNeighbors();
  }

  aboutToDisappear(): void {
    this.previewActive = false;
    this.previewSession?.release(); this.previewSession = undefined;
    this.prefetchToken.cancel();
    this.mediaActions.cancel();
  }

  private prefetchNeighbors(): void {
    this.prefetchToken.cancel(); this.prefetchToken = new MediaRequestCancellation();
    if (appSettings.imageQuality === 'economy') { return; }
    const token: MediaRequestCancellation = this.prefetchToken;
    const side: number = this.previewSidePx();
    [this.currentIndex - 1, this.currentIndex + 1].forEach((index: number): void => {
      const url: string = this.routeParam.imageUrls[index] ?? '';
      if (url.length === 0) { return; }
      const picture = ImageQualityPolicy.picture(url, this.routeParam.pictures[index]);
      const previewUrl: string = ImageQualityPolicy.preview(picture, appSettings.imageQuality);
      imageFileCache.acquire(previewUrl, false, token, 1)
        .then((lease): void => {
          lease?.release();
          if (token.cancelled || side <= 0) { return; }
          previewImageCache.acquire(previewUrl, side, token, false)
            .then((preview): void => { preview?.release(); }).catch((): void => {});
        }).catch((): void => {});
    });
  }

  /** 按窗口尺寸估算的稳定预览解码边长；首帧即可与缓存键对齐。 */
  private previewSidePx(): number {
    if (deviceService.windowWidthVp <= 0 || deviceService.windowHeightVp <= 0) { return 0; }
    const longest: number = Math.max(deviceService.windowWidthVp, deviceService.windowHeightVp);
    return ImageQualityPolicy.previewSide(Math.ceil(this.getUIContext().vp2px(longest)));
  }

  private close(): void {
    this.navPathStack.pop();
  }

  private hostContext(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  private currentUrl(): string {
    if (this.currentIndex < 0 || this.currentIndex >= this.routeParam.imageUrls.length) {
      return '';
    }
    return this.routeParam.imageUrls[this.currentIndex];
  }

  private toggleControls(): void {
    this.onControlsVisibleChange(!this.controlsVisible);
  }

  private bottomBarStyle(): HdsTabsFloatingStyle {
    const width: Resource = $r('app.float.preview_action_bar_width');
    const barWidth: HdsBarWidthRangeOptions = {
      smallWidth: width,
      mediumWidth: width,
      largeWidth: width
    };
    const style: HdsTabsFloatingStyle = {
      barWidth: barWidth,
      barBottomMargin: safeArea.bottomInsetVp,
      gradientMask: { maskColor: Color.Transparent },
      lightColor: ThemeColorController.brand(),
      systemMaterialEffect: MaterialController.params(appSettings.materialType,
        appSettings.materialLevel, appSettings.immersiveOn && this.controlsVisible)
    };
    return style;
  }

  private notifyMediaResult(result: MediaActionResult, isShare: boolean = false): void {
    if (result.success) {
      if (!isShare) {
        notificationService.showSuccess(this.getUIContext(), $r('app.string.notice_media_saved'));
      }
      return;
    }
    if (result.cancelled) {
      notificationService.showInfo(this.getUIContext(), $r('app.string.notice_media_cancelled'));
      return;
    }
    notificationService.showError(this.getUIContext(), isShare && result.message === 'share'
      ? $r('app.string.notice_share_failed') : $r('app.string.notice_media_failed'));
  }

  private async saveImage(): Promise<void> {
    this.notifyMediaResult(await mediaActionService.save(this.hostContext(), this.mediaActions,
      this.currentUrl(), MediaActionKind.IMAGE));
  }

  @Builder
  PreviewContent() {
    if (this.routeParam.imageUrls.length > 0) {
      Swiper(this.swiperController) {
        ForEach(this.routeParam.imageUrls, (imageUrl: string, imageIndex: number) => {
          Stack() {
            if (this.previewActive && imageIndex === this.currentIndex) {
              ImagePreviewItem({
                picture: ImageQualityPolicy.picture(imageUrl, this.routeParam.pictures[imageIndex]),
                active: true,
                controlsVisible: this.controlsVisible,
                sideHintPx: this.previewSidePx(),
                onInteractionChange: (locked: boolean): void => { if (imageIndex === this.currentIndex) { this.interactionLocked = locked; } },
                onTap: () => this.toggleControls()
              })
            } else if (this.previewActive && Math.abs(imageIndex - this.currentIndex) === 1) {
              ImagePreviewStill({
                picture: ImageQualityPolicy.picture(imageUrl, this.routeParam.pictures[imageIndex]),
                sidePx: this.previewSidePx()
              })
            }
          }.width('100%').height('100%')
        }, (imageUrl: string, imageIndex: number) => imageUrl + imageIndex.toString())
      }
      .width('100%')
      .height('100%')
      .index(this.currentIndex)
      .indicator(false)
      .disableSwipe(this.interactionLocked)
      .cachedCount(1)
      .loop(false)
      .onChange((imageIndex: number) => {
        this.mediaActions.cancel();
        this.interactionLocked = false;
        this.currentIndex = imageIndex;
        this.prefetchNeighbors();
        this.onIndexChange(imageIndex);
      })
    } else {
      Text($r('app.string.media_load_failed'))
        .attributeModifier(new AppTextStyle(AppTextRole.BODY))
        .fontColor($r('sys.color.white'))
        .textAlign(TextAlign.Center)
        .width('100%')
        .height('100%')
    }
  }

  @Builder
  BottomBarBackdrop() {
    Row()
      .width('100%')
      .height(this.controlsVisible ? $r('app.float.preview_action_bar_height') : 0)
  }

  @Builder
  PreviewTabs() {
    HdsTabs() {
      TabContent() {
        this.PreviewContent()
      }
      .tabBar(this.BottomBarBackdrop())
    }
    .barPosition(BarPosition.End)
    .barOverlap(true)
    .barHeight(this.controlsVisible ? $r('app.float.preview_action_bar_height') : 0)
    .scrollable(false)
    .barBackgroundColor(this.controlsVisible ? $r('app.color.hm_preview_control') : Color.Transparent)
    .barFloatingStyle(this.bottomBarStyle())
    .width('100%')
    .height('100%')
  }

  @Builder
  BottomControls() {
    Row({ space: $r('app.float.space_16') }) {
      Button() {
        AppIcon({ icon: AppIconName.CLOSE, iconSize: $r('app.float.icon_primary_size'), tint: ThemeColorController.brand() })
      }
      .width($r('app.float.icon_button_size'))
      .height($r('app.float.icon_button_size'))
      .padding(0)
      .buttonStyle(ButtonStyleMode.TEXTUAL)
      .backgroundColor(Color.Transparent)
      .accessibilityText($r('app.string.action_close'))
      .onClick(() => this.close())
      .id('image-preview-close')
      .constraintSize({ minHeight: $r('app.float.control_min_height') })
      Button() {
        AppIcon({ icon: AppIconName.DOWNLOAD, iconSize: $r('app.float.icon_primary_size'), tint: this.currentUrl().length === 0 || this.mediaActions.busy()
            ? $r('app.color.hm_text_secondary') : ThemeColorController.brand() })
      }
      .width($r('app.float.icon_button_size'))
      .height($r('app.float.icon_button_size'))
      .padding(0)
      .buttonStyle(ButtonStyleMode.TEXTUAL)
      .backgroundColor(Color.Transparent)
      .accessibilityText($r('app.string.action_save_image'))
      .enabled(this.currentUrl().length > 0 && !this.mediaActions.busy())
      .onClick(() => this.saveImage())
      .id('image-preview-save')
      .constraintSize({ minHeight: $r('app.float.control_min_height') })
    }
    .width($r('app.float.preview_action_bar_width'))
    .height($r('app.float.preview_action_bar_height'))
    .justifyContent(FlexAlign.Center)
    .margin({ bottom: safeArea.bottomInsetVp })
  }

  @Builder
  ControlsOverlay() {
    Column() {
      Blank()
      this.BottomControls()
    }
    .width('100%')
    .height('100%')
    .hitTestBehavior(HitTestMode.Transparent)
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      this.PreviewTabs()
      if (this.controlsVisible) {
        this.ControlsOverlay()
      }
      if (this.mediaActions.busy()) {
        MediaActionOverlay({
          controller: this.mediaActions,
          onCancel: () => this.mediaActions.cancel()
        })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.hm_video_background'))
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
