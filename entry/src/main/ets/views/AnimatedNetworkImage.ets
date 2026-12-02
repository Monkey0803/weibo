import { AnimatedDrawableDescriptor, AnimationOptions } from '@kit.ArkUI';
import { image } from '@kit.ImageKit';
import { AnimatedImageFrames, AnimatedImageRequest, animatedImageService } from '../service/AnimatedImageService';

@ComponentV2
export struct AnimatedNetworkImage {
  @Param imageUrl: string = '';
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

  @Monitor('imageUrl')
  private sourceChanged(): void {
    if (!this.disposed) {
      this.releaseAnimation();
      this.loading = true;
      this.animationUnavailable = false;
      this.fallbackReady = false;
      this.loadAnimation();
    }
  }

  aboutToAppear(): void {
    this.disposed = false;
    this.loading = true;
    this.animationUnavailable = false;
    this.fallbackReady = false;
    this.loadAnimation();
  }

  aboutToDisappear(): void {
    this.disposed = true;
    this.loadGeneration += 1;
    this.request?.cancel();
    this.request = undefined;
    this.releaseAnimation();
  }

  private async loadAnimation(): Promise<void> {
    const generation: number = ++this.loadGeneration;
    this.request?.cancel();
    const request: AnimatedImageRequest = animatedImageService.request(this.imageUrl, this.maxSidePx, this.memoryBudgetBytes);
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

  private async releaseAnimation(): Promise<void> {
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
        Image(this.imageUrl)
          .width('100%')
          .height('100%')
          .objectFit(this.fitMode)
          .onComplete(() => this.fallbackReady = true)
          .onError(() => this.onLoadFailed())
          .onClick(() => this.onTap())
        if (this.previewPixelMap !== undefined && !this.fallbackReady) {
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
        } else {
          LoadingProgress()
            .width($r('app.float.progress_size'))
            .height($r('app.float.progress_size'))
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor($r('app.color.hm_media_placeholder'))
    }
  }
}
