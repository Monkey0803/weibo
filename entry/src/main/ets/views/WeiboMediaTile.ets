import { imageFileCache } from '../service/ImageResources';
import { AppTextStyle, AppTextRole } from '../common/styles/AppVisualStyles';
import { AnimatedImageService, animatedImageService } from '../service/AnimatedImageService';
import { AnimatedNetworkImage } from './AnimatedNetworkImage';
import { CachedNetworkImage } from './CachedNetworkImage';
import { WeiboPicture } from '../model/WeiboModels';
import { ImageQualityPolicy } from '../service/ImageQualityPolicy';

@ComponentV2
export struct WeiboMediaTile {
  @Param imageUrl: string = '';
  @Param picture: WeiboPicture | undefined = undefined;
  @Local detectedAnimated: boolean = false;
  @Local detectedLong: boolean = false;
  @Param compactFailure: boolean = true;
  @Param imageIndex: number = 0;
  @Param remainingCount: number = 0;
  @Event onOpen: (imageIndex: number) => void = (imageIndex: number): void => {};
  @Local sidePx: number = 0;
  @Local imageVisible: boolean = false;
  private tileWidthPx: number = 0;
  private tileHeightPx: number = 0;

  aboutToAppear(): void {
    this.registerPictureVariants();
  }

  aboutToReuse(): void {
    this.registerPictureVariants();
    if (this.tileWidthPx > 0 && this.tileHeightPx > 0) {
      this.sidePx = ImageQualityPolicy.tileSide(this.tileWidthPx, this.tileHeightPx);
    }
  }

  private registerPictureVariants(): void {
    if (this.picture !== undefined) {
      imageFileCache.registerVariants([this.picture.originalUrl, this.picture.screenUrl, this.picture.thumbnailUrl], this.picture.id);
    }
  }

  private tileUrl(): string { return ImageQualityPolicy.list(ImageQualityPolicy.picture(this.imageUrl, this.picture)); }

  private openImage(): void {
    this.onOpen(this.imageIndex);
  }

  private shouldAnimate(): boolean {
    return this.imageVisible && !animatedImageService.previewActive && (this.detectedAnimated || AnimatedImageService.isCandidate(this.tileUrl()));
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      CachedNetworkImage({
        imageUrl: this.tileUrl(), small: true, compactFailure: this.compactFailure, sidePx: this.sidePx, active: this.imageVisible && this.sidePx > 0,
        onImageInfo: (pixelWidth: number, pixelHeight: number, animated: boolean): void => {
          this.detectedAnimated = animated;
          this.detectedLong = pixelWidth > 0 && pixelHeight / pixelWidth >= 3;
        }
      })
      if (this.shouldAnimate()) {
        AnimatedNetworkImage({ imageUrl: this.tileUrl(), detectedAnimated: this.detectedAnimated, overlayOnPreview: true, fitMode: ImageFit.Cover,
          maxSidePx: 360, memoryBudgetBytes: 12 * 1024 * 1024 })
      }
      if (this.detectedLong || (this.picture !== undefined && ImageQualityPolicy.isLong(this.picture))) {
        Column() {
          Blank()
          Row() {
            Blank()
            Text($r('app.string.image_long'))
              .attributeModifier(new AppTextStyle(AppTextRole.COMPACT)).fontColor($r('sys.color.white'))
              .padding($r('app.float.space_4')).backgroundColor($r('app.color.hm_scrim'))
          }
        }.width('100%').height('100%').padding($r('app.float.space_8')).hitTestBehavior(HitTestMode.None)
      }
      if (this.remainingCount > 0) {
        Text($r('app.string.post_image_more', this.remainingCount))
          .attributeModifier(new AppTextStyle(AppTextRole.TITLE))
          .fontWeight(FontWeight.Bold)
          .fontColor($r('sys.color.white'))
          .width('100%')
          .height('100%')
          .textAlign(TextAlign.Center)
          .backgroundColor($r('app.color.hm_scrim'))
      }
    }
    .width('100%')
    .height('100%')
    .clip(true)
    .borderRadius($r('app.float.radius_media'))
    .onClick(() => this.openImage())
    .onAreaChange((_old: Area, area: Area): void => {
      const ui = this.getUIContext();
      this.tileWidthPx = ui.vp2px(Number(area.width));
      this.tileHeightPx = ui.vp2px(Number(area.height));
      this.sidePx = ImageQualityPolicy.tileSide(this.tileWidthPx, this.tileHeightPx);
    })
    .onVisibleAreaChange([0.0, 0.25], (isVisible: boolean, currentRatio: number) => {
      this.imageVisible = isVisible && currentRatio >= 0.25;
    })
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Up) {
        event.stopPropagation();
      }
    })
  }
}
