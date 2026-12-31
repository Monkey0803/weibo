import { CachedNetworkImage } from './CachedNetworkImage';
import { AnimatedDrawableDescriptor, AnimationOptions } from '@kit.ArkUI';
import { image } from '@kit.ImageKit';
import { AnimatedImageFrames, AnimatedImageRequest, animatedImageService } from '../service/AnimatedImageService';

@ComponentV2
export struct AnimatedNetworkImage {
  @Param imageUrl: string = '';
  @Param detectedAnimated: boolean = false;
  @Param previewMode: boolean = false;
  @Param overlayOnPreview: boolean = false;
  @Param fitMode: ImageFit = ImageFit.Cover;
  @Param maxSidePx: number = 360;
  @Param memoryBudgetBytes: number = 12 * 1024 * 1024;
  @Param previewPixelMap: image.PixelMap | undefined = undefined;
  @Event onTap: () => void = (): void => {};
  @Event onFirstFrame: (frame: image.PixelMap) => Promise<void> = async (_frame: image.PixelMap): Promise<void> => {};
  @Event onLoadFailed: () => void = (): void => {};
  @Local animatedSource: AnimatedDrawableDescriptor | undefined = undefined;
  @Local loading: boolean = true;
  @Local animationUnavailable: boolean = false;
  @Local fallbackReady: boolean = false;
  private request: AnimatedImageRequest | undefined = undefined;
  private decodedFrames: AnimatedImageFrames | undefined = undefined;
  private loadGeneration: number = 0;
  private disposed: boolean = false;
  private cleanupTail: Promise<void> = Promise.resolve();
  private unregisterInlineStop: (() => void) | undefined = undefined;

  @Monitor('imageUrl')
  private sourceChanged(): void { if (!this.disposed) { this.restartAnimation(); } }

  private async restartAnimation(): Promise<void> {
    const generation: number = this.loadGeneration + 1;
    await this.suspend();
    if (this.disposed || generation !== this.loadGeneration) { return; }
    this.loading = true; this.animationUnavailable = false; this.fallbackReady = false;
    this.loadAnimation();
  }

  aboutToAppear(): void {
    this.startAnimation();
  }

  aboutToDisappear(): void {
    this.stopAnimation();
  }

  aboutToRecycle(): void {
    this.stopAnimation();
  }

  aboutToReuse(): void {
    this.startAnimation();
  }

  private startAnimation(): void {
    this.disposed = false;
    if (!this.previewMode) {
      this.unregisterInlineStop = animatedImageService.registerInlineStop((): Promise<void> => this.suspend());
    }
    this.loading = true;
    this.animationUnavailable = false;
    this.fallbackReady = false;
    this.loadAnimation();
  }

  private stopAnimation(): void {
    this.disposed = true;
    this.unregisterInlineStop?.(); this.unregisterInlineStop = undefined;
    this.suspend();
  }

  private async loadAnimation(): Promise<void> {
    const generation: number = ++this.loadGeneration;
    this.request?.cancel();
    await this.cleanupTail;
    if (this.previewMode) { await animatedImageService.previewReady(); }
    if (this.disposed || generation !== this.loadGeneration || (!this.previewMode && animatedImageService.previewActive)) { return; }
    const request: AnimatedImageRequest = animatedImageService.request(this.imageUrl, this.maxSidePx, this.memoryBudgetBytes, this.detectedAnimated, this.previewMode);
    this.request = request;
    const frames: AnimatedImageFrames | undefined = await request.promise;
    if (this.request === request) { this.request = undefined; }
    if (this.disposed || generation !== this.loadGeneration) {
      if (frames !== undefined) {
        await frames.release();
      }
      return;
    }
    if (frames === undefined) {
      this.loading = false;
      this.animationUnavailable = true;
      return;
    }
    try {
      await this.onFirstFrame(frames.pixelMaps[0]);
      if (this.disposed || generation !== this.loadGeneration) {
        await frames.release();
        return;
      }
      const options: AnimationOptions = {
        frameDurations: frames.frameDurations,
        iterations: -1,
        autoPlay: true
      };
      this.animatedSource = new AnimatedDrawableDescriptor(frames.pixelMaps, options);
      this.decodedFrames = frames;
      this.loading = false;
    } catch (error) {
      await frames.release();
      this.loading = false;
      this.animationUnavailable = true;
    }
  }

  private async suspend(): Promise<void> {
    this.loadGeneration++;
    const request: AnimatedImageRequest | undefined = this.request; this.request = undefined; request?.cancel();
    this.cleanupTail = Promise.all([this.cleanupTail, this.releaseAnimation(), request?.settled ?? Promise.resolve()])
      .then((): void => {});
    await this.cleanupTail;
  }

  private async releaseAnimation(): Promise<void> {
    try { this.animatedSource?.getAnimationController()?.stop(); }
    catch (error) { /* Already detached native images may have no controller. */ }
    const frames: AnimatedImageFrames | undefined = this.decodedFrames;
    this.decodedFrames = undefined;
    this.animatedSource = undefined;
    if (frames !== undefined) {
      await frames.release();
    }
  }

  build() {
    if (this.animatedSource !== undefined) {
      Image(this.animatedSource)
        .width('100%')
        .height('100%')
        .objectFit(this.fitMode)
        .onClick(() => this.onTap())
    } else if (this.animationUnavailable) {
      Stack({ alignContent: Alignment.Center }) {
        CachedNetworkImage({ imageUrl: this.imageUrl, fitMode: this.fitMode, small: true, sidePx: this.maxSidePx })
        if (this.previewPixelMap !== undefined) {
          Image(this.previewPixelMap)
            .width('100%')
            .height('100%')
            .objectFit(this.fitMode)
        }
      }
      .width('100%')
      .height('100%')
    } else if (this.loading) {
      Stack() {
        if (this.previewPixelMap !== undefined) {
          Image(this.previewPixelMap)
            .width('100%')
            .height('100%')
            .objectFit(this.fitMode)
        } else if (!this.overlayOnPreview) {
          LoadingProgress()
            .width($r('app.float.progress_size'))
            .height($r('app.float.progress_size'))
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.overlayOnPreview ? Color.Transparent : $r('app.color.hm_media_placeholder'))
    }
  }
}
