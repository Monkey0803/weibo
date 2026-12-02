import { secureMediaTransport } from './SecureMediaTransport';
import { image } from '@kit.ImageKit';
import { AnimatedImageService } from './AnimatedImageService';

const MAX_IMAGE_BYTES: number = 12 * 1024 * 1024;
const MAX_ANIMATED_IMAGE_BYTES: number = 20 * 1024 * 1024;
const MAX_CACHE_BYTES: number = 24 * 1024 * 1024;
const MAX_SIDE: number = 720;

class CachedPreviewImage {
  readonly pixelMap: image.PixelMap;
  readonly bytes: number;

  constructor(pixelMap: image.PixelMap, bytes: number) {
    this.pixelMap = pixelMap;
    this.bytes = bytes;
  }
}

/** Small, temporary previews shared by the feed tile and image viewer. */
export class PreviewImageCache {
  private entries: Map<string, CachedPreviewImage> = new Map();
  private pending: Map<string, Promise<image.PixelMap | undefined>> = new Map();
  private totalBytes: number = 0;

  get(url: string): image.PixelMap | undefined {
    const entry: CachedPreviewImage | undefined = this.entries.get(url);
    if (entry !== undefined) {
      this.entries.delete(url);
      this.entries.set(url, entry);
    }
    return entry?.pixelMap;
  }

  prefetch(url: string): void {
    this.load(url).catch(() => {});
  }

  /** Retain a separate first-frame copy before the animated tile becomes visible. */
  async storeFirstFrame(url: string, frame: image.PixelMap): Promise<void> {
    if (this.get(url) !== undefined) {
      return;
    }
    try {
      const info: image.ImageInfo = await frame.getImageInfo();
      const bytes: number = frame.getPixelBytesNumber();
      if (bytes > MAX_CACHE_BYTES) {
        return;
      }
      const pixels: ArrayBuffer = new ArrayBuffer(bytes);
      await frame.readPixelsToBuffer(pixels);
      const copy: image.PixelMap = await image.createPixelMap(pixels, {
        size: info.size,
        srcPixelFormat: image.PixelMapFormat.RGBA_8888,
        pixelFormat: image.PixelMapFormat.RGBA_8888
      });
      this.store(url, copy, bytes);
    } catch (error) {
      // The animation can still play if making a preview copy fails.
    }
  }

  async load(url: string): Promise<image.PixelMap | undefined> {
    const cached: image.PixelMap | undefined = this.get(url);
    if (cached !== undefined) {
      return cached;
    }
    const existing: Promise<image.PixelMap | undefined> | undefined = this.pending.get(url);
    if (existing !== undefined) {
      return existing;
    }
    const task: Promise<image.PixelMap | undefined> = this.downloadAndDecode(url);
    this.pending.set(url, task);
    try {
      return await task;
    } finally {
      this.pending.delete(url);
    }
  }

  private async downloadAndDecode(url: string): Promise<image.PixelMap | undefined> {
    if (url.length === 0) {
      return undefined;
    }
    const buffer: ArrayBuffer | undefined = await secureMediaTransport.download(url,
      AnimatedImageService.isCandidate(url) ? MAX_ANIMATED_IMAGE_BYTES : MAX_IMAGE_BYTES);
    if (buffer === undefined) { return undefined; }

    let source: image.ImageSource;
    try {
      source = image.createImageSource(buffer);
    } catch (error) {
      return undefined;
    }
    try {
      const info: image.ImageInfo = await source.getImageInfo();
      const scale: number = Math.min(1, MAX_SIDE / Math.max(info.size.width, info.size.height));
      const width: number = Math.max(1, Math.round(info.size.width * scale));
      const height: number = Math.max(1, Math.round(info.size.height * scale));
      const pixelMap: image.PixelMap = await source.createPixelMap({
        desiredSize: { width: width, height: height },
        desiredPixelFormat: image.PixelMapFormat.RGBA_8888
      });
      const bytes: number = width * height * 4;
      return this.store(url, pixelMap, bytes);
    } catch (error) {
      return undefined;
    } finally {
      await source.release();
    }
  }

  private store(url: string, pixelMap: image.PixelMap, bytes: number): image.PixelMap {
    const existing: image.PixelMap | undefined = this.get(url);
    if (existing !== undefined) {
      pixelMap.release().catch(() => {});
      return existing;
    }
    while (this.totalBytes + bytes > MAX_CACHE_BYTES && this.entries.size > 0) {
      const oldestUrl: string = this.entries.keys().next().value as string;
      const oldest: CachedPreviewImage | undefined = this.entries.get(oldestUrl);
      this.entries.delete(oldestUrl);
      if (oldest !== undefined) {
        this.totalBytes -= oldest.bytes;
        oldest.pixelMap.release().catch(() => {});
      }
    }
    this.entries.set(url, new CachedPreviewImage(pixelMap, bytes));
    this.totalBytes += bytes;
    return pixelMap;
  }
}

export const previewImageCache: PreviewImageCache = new PreviewImageCache();
