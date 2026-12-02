import { AnimatedImageLimits } from '../common/constants/AnimatedImageLimits';
import { MediaRequestCancellation } from './MediaRequestCancellation';
import { secureMediaTransport } from './SecureMediaTransport';
import { image } from '@kit.ImageKit';
import { ImageSupport } from './ImageSupport';

export class AnimatedImageRequest {
  readonly promise: Promise<AnimatedImageFrames | undefined>;
  private readonly cancelAction: () => void;
  constructor(promise: Promise<AnimatedImageFrames | undefined>, cancelAction: () => void) {
    this.promise = promise; this.cancelAction = cancelAction;
  }
  cancel(): void { this.cancelAction(); }
}

class AnimatedImageLoadTask {
  readonly cancellation: MediaRequestCancellation = new MediaRequestCancellation();
  readonly url: string;
  readonly maxSidePx: number;
  readonly memoryBudgetBytes: number;
  readonly resolve: (frames: AnimatedImageFrames | undefined) => void;

  constructor(url: string, maxSidePx: number, memoryBudgetBytes: number,
    resolve: (frames: AnimatedImageFrames | undefined) => void) {
    this.url = url;
    this.maxSidePx = maxSidePx;
    this.memoryBudgetBytes = memoryBudgetBytes;
    this.resolve = resolve;
  }
}

export class AnimatedImageFrames {
  readonly pixelMaps: Array<image.PixelMap>;
  readonly frameDurations: Array<number>;
  private readonly owner: AnimatedImageService;
  private readonly decodedBytes: number;
  private released: boolean = false;

  constructor(pixelMaps: Array<image.PixelMap>, frameDurations: Array<number>,
    owner: AnimatedImageService, decodedBytes: number) {
    this.pixelMaps = pixelMaps;
    this.frameDurations = frameDurations;
    this.owner = owner;
    this.decodedBytes = decodedBytes;
  }

  async release(): Promise<void> {
    if (this.released) {
      return;
    }
    this.released = true;
    for (let index: number = 0; index < this.pixelMaps.length; index += 1) {
      try {
        await this.pixelMaps[index].release();
      } catch (error) {
        // A single failed release must not prevent the remaining animation frames from being freed.
      }
    }
    this.owner.releaseDecodedBytes(this.decodedBytes);
  }
}

export class AnimatedImageService {
  private activeLoads: number = 0;
  private decodedBytes: number = 0;
  private queue: AnimatedImageLoadTask[] = [];
  private readonly loader: ((url: string, maxSidePx: number, memoryBudgetBytes: number,
    cancellation: MediaRequestCancellation) => Promise<AnimatedImageFrames | undefined>) | undefined;

  constructor(loader?: (url: string, maxSidePx: number, memoryBudgetBytes: number,
    cancellation: MediaRequestCancellation) => Promise<AnimatedImageFrames | undefined>) { this.loader = loader; }

  static isCandidate(url: string): boolean {
    const queryIndex: number = url.indexOf('?');
    const cleanUrl: string = (queryIndex >= 0 ? url.substring(0, queryIndex) : url).toLowerCase();
    return cleanUrl.endsWith('.gif') || cleanUrl.endsWith('.webp');
  }

  async load(url: string, maxSidePx: number, memoryBudgetBytes: number): Promise<AnimatedImageFrames | undefined> {
    return await this.request(url, maxSidePx, memoryBudgetBytes).promise;
  }

  request(url: string, maxSidePx: number, memoryBudgetBytes: number): AnimatedImageRequest {
    if (!AnimatedImageService.isCandidate(url)) {
      return new AnimatedImageRequest(Promise.resolve<AnimatedImageFrames | undefined>(undefined), (): void => {});
    }
    let task: AnimatedImageLoadTask | undefined = undefined;
    const promise: Promise<AnimatedImageFrames | undefined> = new Promise<AnimatedImageFrames | undefined>(
      (resolve: (frames: AnimatedImageFrames | undefined) => void): void => {
        task = new AnimatedImageLoadTask(url, maxSidePx, memoryBudgetBytes, resolve);
        if (this.queue.length >= AnimatedImageLimits.WAITING_LOADS) {
          const oldest: AnimatedImageLoadTask | undefined = this.queue.shift();
          if (oldest !== undefined) { this.cancelTask(oldest); }
        }
        this.queue.push(task);
        this.drainQueue();
      });
    return new AnimatedImageRequest(promise, (): void => { if (task !== undefined) { this.cancelTask(task); } });
  }

  private cancelTask(task: AnimatedImageLoadTask): void {
    task.cancellation.cancel();
    this.queue = this.queue.filter((queued: AnimatedImageLoadTask): boolean => queued !== task);
    task.resolve(undefined);
    this.drainQueue();
  }

  releaseDecodedBytes(bytes: number): void {
    this.decodedBytes = Math.max(0, this.decodedBytes - bytes);
    this.drainQueue();
  }

  private drainQueue(): void {
    while (this.activeLoads < AnimatedImageLimits.CONCURRENT_LOADS && this.queue.length > 0 &&
      this.decodedBytes < AnimatedImageLimits.DECODED_BYTES) {
      const task: AnimatedImageLoadTask | undefined = this.queue.shift();
      if (task === undefined) {
        return;
      }
      this.activeLoads += 1;
      const work: Promise<AnimatedImageFrames | undefined> = this.loader === undefined ?
        this.performLoad(task.url, task.maxSidePx, task.memoryBudgetBytes, task.cancellation) :
        this.loader(task.url, task.maxSidePx, task.memoryBudgetBytes, task.cancellation);
      work
        .then(async (frames: AnimatedImageFrames | undefined): Promise<void> => {
          if (task.cancellation.cancelled && frames !== undefined) { await frames.release(); }
          this.activeLoads -= 1;
          task.resolve(task.cancellation.cancelled ? undefined : frames);
          this.drainQueue();
        })
        .catch((): void => {
          this.activeLoads -= 1;
          task.resolve(undefined);
          this.drainQueue();
        });
    }
  }

  private async performLoad(url: string, maxSidePx: number,
    memoryBudgetBytes: number, cancellation: MediaRequestCancellation): Promise<AnimatedImageFrames | undefined> {
    if (cancellation.cancelled) { return undefined; }
    const buffer: ArrayBuffer | undefined = await this.download(url, cancellation);
    if (cancellation.cancelled || buffer === undefined || !ImageSupport.isAnimatedFormat(buffer)) {
      return undefined;
    }
    const source: image.ImageSource = image.createImageSource(buffer);
    let owned: Array<image.PixelMap> = [];
    try {
      const frameCount: number = await source.getFrameCount();
      if (cancellation.cancelled || frameCount <= 1) {
        return undefined;
      }
      const info: image.ImageInfo = await source.getImageInfo();
      if (cancellation.cancelled) { return undefined; }
      const desiredSize: image.Size = this.desiredSize(info.size, frameCount, maxSidePx, memoryBudgetBytes);
      const options: image.DecodingOptions = {
        desiredSize: desiredSize,
        desiredPixelFormat: image.PixelMapFormat.RGBA_8888
      };
      const pixelMaps: Array<image.PixelMap> = await source.createPixelMapList(options);
      owned = pixelMaps;
      if (cancellation.cancelled || pixelMaps.length <= 1) {
        return undefined;
      }
      const frameDurations: Array<number> = this.normalizeDurations(
        await source.getDelayTimeList(), pixelMaps.length);
      const decodedBytes: number = desiredSize.width * desiredSize.height * 4 * pixelMaps.length;
      if (cancellation.cancelled || this.decodedBytes + decodedBytes > AnimatedImageLimits.DECODED_BYTES) {
        return undefined;
      }
      this.decodedBytes += decodedBytes;
      owned = [];
      return new AnimatedImageFrames(pixelMaps, frameDurations, this, decodedBytes);
    } catch (error) {
      return undefined;
    } finally {
      await this.releasePixelMaps(owned);
      try {
        await source.release();
      } catch (error) {
        // Decoding already has a safe static-image fallback; release failures must not break it.
      }
    }
  }

  private async download(url: string, cancellation: MediaRequestCancellation): Promise<ArrayBuffer | undefined> {
    return secureMediaTransport.download(url, AnimatedImageLimits.MAX_BYTES, cancellation);
  }

  private desiredSize(original: image.Size, frameCount: number, maxSidePx: number,
    memoryBudgetBytes: number): image.Size {
    const originalPixels: number = Math.max(1, original.width * original.height);
    const sideScale: number = Math.min(1, maxSidePx / Math.max(original.width, original.height));
    const memoryScale: number = Math.sqrt(memoryBudgetBytes / Math.max(1, frameCount * 4 * originalPixels));
    const scale: number = Math.min(sideScale, memoryScale);
    return {
      width: Math.max(1, Math.round(original.width * scale)),
      height: Math.max(1, Math.round(original.height * scale))
    };
  }

  private normalizeDurations(sourceDurations: Array<number>, frameCount: number): Array<number> {
    const durations: Array<number> = [];
    for (let index: number = 0; index < frameCount; index += 1) {
      const duration: number = sourceDurations[index] ?? 100;
      durations.push(duration > 0 ? duration : 100);
    }
    return durations;
  }

  private async releasePixelMaps(pixelMaps: Array<image.PixelMap>): Promise<void> {
    for (let index: number = 0; index < pixelMaps.length; index += 1) {
      try {
        await pixelMaps[index].release();
      } catch (error) {
        // Continue releasing the remaining frames.
      }
    }
  }
}

export const animatedImageService: AnimatedImageService = new AnimatedImageService();
