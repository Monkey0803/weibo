import { safeArea } from '../service/SafeAreaController';
import { appTypographyMetrics } from '../common/styles/AppTypographyMetrics';
import { AppVirtualPagedList } from '../common/components/AppVirtualPagedList';
import { imageFileCache } from '../service/ImageResources';
import { WeiboPicture } from '../model/WeiboModels';
import { appSettings } from '../model/AppSettings';
import { ImageQualityPolicy } from '../service/ImageQualityPolicy';
import { ImageViewport } from '../service/ImageViewport';
import { CachedNetworkImage } from './CachedNetworkImage';
import { AnimatedNetworkImage } from './AnimatedNetworkImage';
import { ImageRegionTile } from './ImageRegionTile';
import { AppTextStyle, AppTextRole } from '../common/styles/AppVisualStyles';
import { ThemeColorController } from '../service/ThemeColorController';

@ComponentV2
export struct ImagePreviewItem {
  @Param picture: WeiboPicture = new WeiboPicture();
  @Param active: boolean = false;
  @Param controlsVisible: boolean = true;
  /** 首轮布局前按窗口尺寸估算的稳定解码边长，避免等待 onAreaChange 造成首帧空白。 */
  @Param sideHintPx: number = 0;
  @Event onTap: () => void = (): void => {};
  @Event onInteractionChange: (locked: boolean) => void = (_locked: boolean): void => {};
  @Local viewport: ImageViewport = new ImageViewport();
  @Local selectedUrl: string = '';
  @Local animated: boolean = false;
  @Local reading: boolean = false;
  @Local regionReady: boolean = false;
  @Local longTileKeys: string[] = [];
  private reader: Scroller = new Scroller();

  aboutToAppear(): void {
    imageFileCache.registerVariants([this.picture.originalUrl, this.picture.screenUrl, this.picture.thumbnailUrl], this.picture.id);
    this.selectedUrl = ImageQualityPolicy.preview(this.picture, appSettings.imageQuality);
  }
  aboutToDisappear(): void { this.onInteractionChange(false); }
  @Monitor('active')
  private activeChanged(): void {
    this.viewport.reset(); this.reading = false; this.regionReady = false; this.onInteractionChange(false);
  }
  private sidePx(): number {
    const side: number = Math.max(this.viewport.viewportWidth, this.viewport.viewportHeight);
    if (side > 0) { return ImageQualityPolicy.previewSide(Math.ceil(this.getUIContext().vp2px(side))); }
    return ImageQualityPolicy.previewSide(this.sideHintPx);
  }
  private measured(): boolean { return this.viewport.viewportWidth > 0 && this.viewport.viewportHeight > 0; }
  private ready(): boolean { return this.measured() || this.sideHintPx > 0; }
  private settle(): void {
    this.getUIContext().animateTo({ duration: 180, curve: Curve.EaseOut }, (): void => this.viewport.clamp());
    this.regionReady = this.viewport.scale > 1;
    this.onInteractionChange(this.viewport.scale > 1 || this.reading);
  }
  private toggleZoom(event: GestureEvent): void {
    this.regionReady = false;
    if (this.viewport.scale > 1) { this.viewport.reset(); }
    else { this.viewport.begin(); this.viewport.zoom(2, event.fingerList[0]?.localX ?? this.viewport.viewportWidth / 2,
      event.fingerList[0]?.localY ?? this.viewport.viewportHeight / 2); }
    this.settle();
  }
  private higher(): string { return ImageQualityPolicy.higher(this.picture, this.selectedUrl); }
  private readLong(): void {
    this.reading = !this.reading; this.viewport.reset(); this.regionReady = false;
    this.onInteractionChange(this.reading);
    if (this.reading) { this.reader = new Scroller(); this.longTileKeys = this.tiles(); }
  }
  private tileHeightPx(): number {
    return Math.max(1, Math.floor(this.viewport.viewportHeight / Math.max(1, this.viewport.viewportWidth) * this.viewport.sourceWidth));
  }
  private tiles(): string[] {
    const count: number = Math.ceil(this.viewport.sourceHeight / this.tileHeightPx());
    return Array.from({ length: Math.min(4096, count) }, (_value: number, index: number): string => this.selectedUrl + ':' + index.toString());
  }
  private tileSourceHeight(index: number): number {
    return Math.max(1, Math.min(this.tileHeightPx(), this.viewport.sourceHeight - index * this.tileHeightPx()));
  }
  private tileDisplayHeight(index: number): number {
    return this.tileSourceHeight(index) * this.viewport.viewportWidth / Math.max(1, this.viewport.sourceWidth);
  }
  private imageLeft(): number { return (this.viewport.viewportWidth - this.viewport.fittedWidth() * this.viewport.scale) / 2 + this.viewport.offsetX; }
  private imageTop(): number { return (this.viewport.viewportHeight - this.viewport.fittedHeight() * this.viewport.scale) / 2 + this.viewport.offsetY; }
  private visibleLeft(): number { return Math.max(0, this.imageLeft()); }
  private visibleTop(): number { return Math.max(0, this.imageTop()); }
  private visibleWidth(): number { return Math.max(0, Math.min(this.viewport.viewportWidth,
    this.imageLeft() + this.viewport.fittedWidth() * this.viewport.scale) - this.visibleLeft()); }
  private visibleHeight(): number { return Math.max(0, Math.min(this.viewport.viewportHeight,
    this.imageTop() + this.viewport.fittedHeight() * this.viewport.scale) - this.visibleTop()); }
  private regionX(): number { return Math.max(0, -this.imageLeft()) * this.viewport.sourceWidth /
    Math.max(1, this.viewport.fittedWidth() * this.viewport.scale); }
  private regionY(): number { return Math.max(0, -this.imageTop()) * this.viewport.sourceHeight /
    Math.max(1, this.viewport.fittedHeight() * this.viewport.scale); }
  private regionWidth(): number { return this.visibleWidth() * this.viewport.sourceWidth /
    Math.max(1, this.viewport.fittedWidth() * this.viewport.scale); }
  private regionHeight(): number { return this.visibleHeight() * this.viewport.sourceHeight /
    Math.max(1, this.viewport.fittedHeight() * this.viewport.scale); }

  @Builder
  NormalImage() {
    Stack() {
      CachedNetworkImage({ imageUrl: this.selectedUrl, previewUrl: ImageQualityPolicy.list(this.picture),
        small: true, fitMode: ImageFit.Contain, sidePx: this.sidePx(), active: this.active && this.ready(),
        onImageInfo: (pixelWidth: number, pixelHeight: number, animated: boolean): void => {
          this.viewport.sourceWidth = pixelWidth; this.viewport.sourceHeight = pixelHeight; this.animated = animated;
        } })
      if (this.active && this.animated) {
        AnimatedNetworkImage({ imageUrl: this.selectedUrl, detectedAnimated: this.animated, previewMode: true, overlayOnPreview: true, fitMode: ImageFit.Contain,
          maxSidePx: this.sidePx(), memoryBudgetBytes: 24 * 1024 * 1024 })
      }
    }.width('100%').height('100%')
      .scale({ x: this.viewport.scale, y: this.viewport.scale })
      .translate({ x: this.viewport.offsetX, y: this.viewport.offsetY })
  }

  private tileIndex(key: string): number { return Number(key.substring(key.lastIndexOf(':') + 1)); }

  @LocalBuilder
  LongTile(item: RepeatItem<string>) {
    ImageRegionTile({ imageUrl: this.selectedUrl, regionY: this.tileIndex(item.item) * this.tileHeightPx(),
      regionWidth: this.viewport.sourceWidth, regionHeight: this.tileSourceHeight(this.tileIndex(item.item)),
      sidePx: this.sidePx(), showStatus: true })
      .width('100%').height(this.tileDisplayHeight(this.tileIndex(item.item)))
  }

  private readerEndOffset(): number {
    try {
      if (!this.controlsVisible) { return 0; }
      const context = this.getUIContext().getHostContext();
      if (context === undefined) { return safeArea.bottomInsetVp; }
      const bar: number = this.getUIContext().px2vp(context.resourceManager.getNumber($r('app.float.preview_action_bar_height').id));
      const minimum: number = this.getUIContext().px2vp(context.resourceManager.getNumber($r('app.float.control_min_height').id));
      const line: number = this.getUIContext().px2vp(context.resourceManager.getNumber($r('app.float.type_body_line_height').id));
      const inset: number = this.getUIContext().px2vp(context.resourceManager.getNumber($r('app.float.space_8').id));
      return bar + Math.max(minimum, line * appTypographyMetrics.fontScale * 2 + inset * 2) + safeArea.bottomInsetVp;
    } catch (error) {
      console.warn('ImagePreviewItem.readerEndOffset failed');
      return 0;
    }
  }

  @Builder
  LongImage() {
    AppVirtualPagedList({ itemKeys: this.longTileKeys, scroller: this.reader, horizontalGutter: 0,
      cachedCount: 1, reuseItems: false, contentEndOffset: this.readerEndOffset(), itemContent: this.LongTile })
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.reading && this.active) { this.LongImage() }
      else {
        Stack({ alignContent: Alignment.TopStart }) {
          this.NormalImage()
          if (this.regionReady && !this.animated && this.active && this.viewport.scale > 1) {
            ImageRegionTile({ imageUrl: this.selectedUrl, regionX: this.regionX(), regionY: this.regionY(),
              regionWidth: this.regionWidth(), regionHeight: this.regionHeight(), sidePx: this.sidePx() })
              .width(this.visibleWidth()).height(this.visibleHeight())
              .position({ x: this.visibleLeft(), y: this.visibleTop() }).hitTestBehavior(HitTestMode.None)
          }
        }.width('100%').height('100%')
        .gesture(GestureGroup(GestureMode.Exclusive,
          TapGesture({ count: 2 }).onAction((event: GestureEvent): void => this.toggleZoom(event)),
          TapGesture({ count: 1 }).onAction((): void => this.onTap())))
        .parallelGesture(PinchGesture({ fingers: 2 })
          .onActionStart((): void => { this.regionReady = false; this.viewport.begin(); this.onInteractionChange(true); })
          .onActionUpdate((event: GestureEvent): void => this.viewport.zoom(event.scale, event.pinchCenterX, event.pinchCenterY))
          .onActionEnd((): void => this.settle()).onActionCancel((): void => this.settle()))
        .parallelGesture(PanGesture({ fingers: 1 }).tag('image-pan').onActionStart((): void => {
          this.regionReady = false; this.viewport.begin();
        }).onActionUpdate((event: GestureEvent): void => {
          if (this.viewport.scale > 1) { this.viewport.pan(event.offsetX, event.offsetY); }
        }).onActionEnd((): void => this.settle()).onActionCancel((): void => this.settle()))
        .onGestureJudgeBegin((info: GestureInfo, _event: BaseGestureEvent): GestureJudgeResult => {
          return info.tag === 'image-pan' && this.viewport.scale <= 1
            ? GestureJudgeResult.REJECT : GestureJudgeResult.CONTINUE;
        })
      }
      if (this.controlsVisible) {
      Column() {
        Blank()
        Row({ space: $r('app.float.space_8') }) {
          if (this.higher().length > 0) {
            Button(this.picture.originalUrl.length > 0 ? $r('app.string.image_view_original') : $r('app.string.image_view_hd'))
              .fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
              .backgroundColor(ThemeColorController.brand())
              .constraintSize({ minHeight: $r('app.float.control_min_height') })
              .onClick((): void => { this.selectedUrl = this.higher(); this.reading = false; this.viewport.reset(); this.regionReady = false; this.onInteractionChange(false); })
          }
          if (this.viewport.sourceWidth > 0 && this.viewport.sourceHeight / this.viewport.sourceWidth >= 3 && !this.animated) {
            Button(this.reading ? $r('app.string.image_read_exit') : $r('app.string.image_read_long'))
              .fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
              .backgroundColor(ThemeColorController.brand())
              .constraintSize({ minHeight: $r('app.float.control_min_height') }).onClick((): void => this.readLong())
          }
        }.width('100%').justifyContent(FlexAlign.Center).margin({ bottom: $r('app.float.space_8') })
        Row()
          .width('100%')
          .height($r('app.float.preview_action_bar_height'))
          .hitTestBehavior(HitTestMode.None)
      }.width('100%').height('100%').padding({ bottom: safeArea.bottomInsetVp }).hitTestBehavior(HitTestMode.Transparent)
      }
    }.width('100%').height('100%').clip(true)
    .onAreaChange((_old: Area, area: Area): void => {
      const resized: boolean = this.viewport.viewportWidth !== Number(area.width) || this.viewport.viewportHeight !== Number(area.height);
      this.viewport.viewportWidth = Number(area.width); this.viewport.viewportHeight = Number(area.height);
      this.viewport.clamp();
      if (resized && this.reading) { this.longTileKeys = this.tiles(); }
    })
  }
}

/** 相邻预览页的静态占位：滑动时就近显示缓存图片，不接管手势、控件和动图播放。 */
@ComponentV2
export struct ImagePreviewStill {
  @Param picture: WeiboPicture = new WeiboPicture();
  @Param sidePx: number = 720;

  build() {
    Stack() {
      CachedNetworkImage({
        imageUrl: ImageQualityPolicy.preview(this.picture, appSettings.imageQuality),
        previewUrl: ImageQualityPolicy.list(this.picture),
        small: true, fitMode: ImageFit.Contain, sidePx: this.sidePx, active: true
      })
    }.width('100%').height('100%')
  }
}
