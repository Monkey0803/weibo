import { AnimatedFrameBudget, AnimatedFrameReservation } from './AnimatedFrameBudget';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { imageFileCache } from './ImageResources';
import { ImageFileLease } from './ImageFileCache';
import { imageDecodeQueue } from './ImageWorkQueue';
import { AnimatedImageLimits } from '../common/constants/AnimatedImageLimits';
import { MediaRequestCancellation } from './MediaRequestCancellation';
import { image } from '@kit.ImageKit';
import { ImageSupport } from './ImageSupport';

export class AnimatedImageRequest {
  readonly promise: Promise<AnimatedImageFrames | undefined>;
  readonly settled: Promise<void>;
  private readonly cancelAction: () => void;
  constructor(promise: Promise<AnimatedImageFrames | undefined>, cancelAction: () => void, settled?: Promise<void>) {
    this.promise = promise; this.cancelAction = cancelAction;
    this.settled = settled ?? promise.then((): void => {}, (): void => {});
  }
  cancel(): void { this.cancelAction(); }
}

export class AnimatedPreviewSession {
  readonly ready: Promise<void>;
  private releaseAction: (() => void) | undefined;
  constructor(ready: Promise<void>, release: () => void) { this.ready = ready; this.releaseAction = release; }
  release(): void { const action = this.releaseAction; this.releaseAction = undefined; action?.(); }
}

class AnimatedImageLoadTask {
  readonly settled: Promise<void>;
  readonly previewMode: boolean;
  running: boolean = false;
  private finishSettled: () => void = (): void => {};
  private finished: boolean = false;
  finish(): void { if (!this.finished) { this.finished = true; this.finishSettled(); } }
  readonly cancellation: MediaRequestCancellation = new MediaRequestCancellation();
  readonly url: string;
  readonly maxSidePx: number;
  readonly memoryBudgetBytes: number;
  readonly resolve: (frames: AnimatedImageFrames | undefined) => void;

  constructor(url: string, maxSidePx: number, memoryBudgetBytes: number,
    resolve: (frames: AnimatedImageFrames | undefined) => void, previewMode: boolean) {
    this.previewMode = previewMode;
    this.settled = new Promise<void>((complete): void => { this.finishSettled = complete; });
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
  fileLease: ImageFileLease | undefined = undefined;
  private readonly reservation: AnimatedFrameReservation | undefined;

  constructor(pixelMaps: Array<image.PixelMap>, frameDurations: Array<number>,
    owner: AnimatedImageService, decodedBytes: number, reservation?: AnimatedFrameReservation) {
    this.reservation = reservation;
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
    if (this.reservation !== undefined) { this.reservation.release(); this.owner.releaseDecodedBytes(0); }
    else { this.owner.releaseDecodedBytes(this.decodedBytes); }
    await this.fileLease?.release(); this.fileLease = undefined;
  }
}

@ObservedV2
export class AnimatedImageService {
  @Trace previewActive: boolean = false;
  private readonly previewOwners: Set<Object> = new Set<Object>();
  private readonly inlineStops: Set<() => Promise<void>> = new Set<() => Promise<void>>();
  private previewTransition: Promise<void> = Promise.resolve();
  private activeLoads: number = 0;
  private readonly budget: AnimatedFrameBudget = new AnimatedFrameBudget(AnimatedImageLimits.DECODED_BYTES);
  private queue: AnimatedImageLoadTask[] = [];
  private readonly tasks: Set<AnimatedImageLoadTask> = new Set<AnimatedImageLoadTask>();
  private readonly loader: ((url: string, maxSidePx: number, memoryBudgetBytes: number,
    cancellation: MediaRequestCancellation) => Promise<AnimatedImageFrames | undefined>) | undefined;

  constructor(loader?: (url: string, maxSidePx: number, memoryBudgetBytes: number,
    cancellation: MediaRequestCancellation) => Promise<AnimatedImageFrames | undefined>) { this.loader = loader; }

  registerInlineStop(stop: () => Promise<void>): () => void {
    this.inlineStops.add(stop); return (): void => { this.inlineStops.delete(stop); };
  }

  beginPreview(): AnimatedPreviewSession {
    const owner: Object = new Object(); this.previewOwners.add(owner); this.previewActive = true;
    const stops: (() => Promise<void>)[] = Array.from(this.inlineStops);
    const inlineTasks: AnimatedImageLoadTask[] = Array.from(this.tasks).filter(
      (task: AnimatedImageLoadTask): boolean => !task.previewMode);
    inlineTasks.forEach((task: AnimatedImageLoadTask): void => this.cancelTask(task));
    const waits: Promise<void>[] = inlineTasks.map((task: AnimatedImageLoadTask): Promise<void> => task.settled);
    stops.forEach((stop: () => Promise<void>): void => {
      waits.push((async (): Promise<void> => { try { await stop(); } catch (error) { /* Detached owners must not block others. */ } })());
    });
    const transition: Promise<void> = Promise.all(waits).then((): void => {});
    this.previewTransition = Promise.all([this.previewTransition, transition]).then((): void => {});
    return new AnimatedPreviewSession(this.previewTransition, (): void => {
      this.previewOwners.delete(owner); this.previewActive = this.previewOwners.size > 0; this.drainQueue();
    });
  }

  previewReady(): Promise<void> { return this.previewTransition; }

  static isCandidate(url: string): boolean {
    const queryIndex: number = url.indexOf('?');
    const cleanUrl: string = (queryIndex >= 0 ? url.substring(0, queryIndex) : url).toLowerCase();
    return cleanUrl.endsWith('.gif') || cleanUrl.endsWith('.webp');
  }

  async load(url: string, maxSidePx: number, memoryBudgetBytes: number): Promise<AnimatedImageFrames | undefined> {
    return await this.request(url, maxSidePx, memoryBudgetBytes).promise;
  }

  request(url: string, maxSidePx: number, memoryBudgetBytes: number, detected: boolean = false, previewMode: boolean = false): AnimatedImageRequest {
    if ((!detected && !AnimatedImageService.isCandidate(url)) || (!previewMode && this.previewActive)) {
      return new AnimatedImageRequest(Promise.resolve<AnimatedImageFrames | undefined>(undefined), (): void => {});
    }
    let complete: (frames: AnimatedImageFrames | undefined) => void = (_frames: AnimatedImageFrames | undefined): void => {};
    const promise: Promise<AnimatedImageFrames | undefined> = new Promise<AnimatedImageFrames | undefined>(
      (resolve): void => { complete = resolve; });
    const task = new AnimatedImageLoadTask(url, maxSidePx, memoryBudgetBytes, complete, previewMode);
    this.tasks.add(task);
    if (this.queue.length >= AnimatedImageLimits.WAITING_LOADS) {
      const oldest: AnimatedImageLoadTask | undefined = this.queue.shift();
      if (oldest !== undefined) { this.cancelTask(oldest); }
    }
    this.queue.push(task); this.drainQueue();
    return new AnimatedImageRequest(promise, (): void => this.cancelTask(task), task.settled);
  }

  private cancelTask(task: AnimatedImageLoadTask): void {
    task.cancellation.cancel();
    this.queue = this.queue.filter((queued: AnimatedImageLoadTask): boolean => queued !== task);
    task.resolve(undefined);
    if (!task.running) { this.tasks.delete(task); task.finish(); }
    this.drainQueue();
  }

  releaseDecodedBytes(bytes: number): void {
    this.budget.releaseHeld(bytes);
    this.drainQueue();
  }

  private drainQueue(): void {
    while (this.activeLoads < AnimatedImageLimits.CONCURRENT_LOADS && this.queue.length > 0 &&
      this.budget.available() > 0) {
      const task: AnimatedImageLoadTask | undefined = this.queue.shift();
      if (task === undefined) {
        return;
      }
      this.activeLoads += 1; task.running = true;
      let work: Promise<AnimatedImageFrames | undefined>;
      try {
        work = this.loader === undefined ?
          this.performLoad(task.url, task.maxSidePx, task.memoryBudgetBytes, task.cancellation) :
          this.loader(task.url, task.maxSidePx, task.memoryBudgetBytes, task.cancellation);
      } catch (error) { work = Promise.resolve<AnimatedImageFrames | undefined>(undefined); }
      work.then(async (frames: AnimatedImageFrames | undefined): Promise<void> => {
        if (task.cancellation.cancelled && frames !== undefined) { await frames.release(); }
        task.resolve(task.cancellation.cancelled ? undefined : frames);
      }).catch((): void => { task.resolve(undefined); }).finally((): void => {
        this.activeLoads--; this.tasks.delete(task); task.finish(); this.drainQueue();
      });
    }
  }

  private async performLoad(url: string, maxSidePx: number,
    memoryBudgetBytes: number, cancellation: MediaRequestCancellation): Promise<AnimatedImageFrames | undefined> {
    if (cancellation.cancelled) { return undefined; }
    const file: ImageFileLease | undefined = await imageFileCache.acquire(url, false, cancellation);
    const buffer: ArrayBuffer | undefined = file?.bytes;
    hilog.debug(0x0000, 'ImageAnimation', 'source bytes=%{public}d animatedHeader=%{public}s held=%{public}d',
      buffer?.byteLength ?? 0, buffer !== undefined && ImageSupport.isAnimatedFormat(buffer) ? 'yes' : 'no', this.budget.heldBytes());
    if (cancellation.cancelled || buffer === undefined || !ImageSupport.isAnimatedFormat(buffer)) {
      await file?.release(); return undefined;
    }
    let source: image.ImageSource | undefined = undefined;
    let owned: Array<image.PixelMap> = [];
    let transferred: boolean = false;
    let reservation: AnimatedFrameReservation | undefined = undefined;
    try {
      const currentSource: image.ImageSource = image.createImageSource(buffer); source = currentSource;
      const frameCount: number = await currentSource.getFrameCount();
      hilog.debug(0x0000, 'ImageAnimation', 'frameCount=%{public}d requestBudget=%{public}d held=%{public}d',
        frameCount, memoryBudgetBytes, this.budget.heldBytes());
      if (cancellation.cancelled || frameCount <= 1) {
        return undefined;
      }
      const info: image.ImageInfo = await currentSource.getImageInfo();
      if (cancellation.cancelled) { return undefined; }
      reservation = this.budget.reserve(info.size.width, info.size.height, frameCount, maxSidePx, memoryBudgetBytes);
      if (reservation === undefined) { return undefined; }
      const desiredSize: image.Size = { width: reservation.plan.pixelWidth, height: reservation.plan.pixelHeight };
      const options: image.DecodingOptions = {
        desiredSize: desiredSize,
        desiredPixelFormat: image.PixelMapFormat.RGBA_8888
      };
      const pixelMaps: Array<image.PixelMap> = await imageDecodeQueue.run<Array<image.PixelMap>>(
        (): Promise<Array<image.PixelMap>> => currentSource.createPixelMapList(options), cancellation, []);
      owned = pixelMaps;
      if (cancellation.cancelled || pixelMaps.length <= 1) {
        return undefined;
      }
      const frameDurations: Array<number> = this.normalizeDurations(
        await currentSource.getDelayTimeList(), pixelMaps.length);
      let decodedBytes: number = 0;
      pixelMaps.forEach((map: image.PixelMap): void => { decodedBytes += map.getPixelBytesNumber(); });
      hilog.debug(0x0000, 'ImageAnimation', 'decoded frames=%{public}d bytes=%{public}d held=%{public}d cancelled=%{public}s',
        pixelMaps.length, decodedBytes, this.budget.heldBytes(), cancellation.cancelled ? 'yes' : 'no');
      if (cancellation.cancelled || !reservation.commit(decodedBytes)) { return undefined; }
      const result = new AnimatedImageFrames(pixelMaps, frameDurations, this, decodedBytes, reservation);
      owned = []; result.fileLease = file; file?.dropBytes(); transferred = true; return result;
    } catch (error) {
      return undefined;
    } finally {
      if (!transferred) { reservation?.release(); await file?.release(); }
      await this.releasePixelMaps(owned);
      try {
        await source?.release();
      } catch (error) {
        // Decoding already has a safe static-image fallback; release failures must not break it.
      }
    }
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
