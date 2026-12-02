import { image } from '@kit.ImageKit';
import { connection } from '@kit.NetworkKit';
import { ImageDiskStorage } from './ImageDiskStorage';
import { ImageFileCache, ImageFileLease } from './ImageFileCache';
import { secureMediaTransport } from './SecureMediaTransport';
import { MediaRequestCancellation } from './MediaRequestCancellation';
import { imageDownloadQueue, imageDecodeQueue } from './ImageWorkQueue';
import { ImageCacheLimits } from '../common/constants/ImageCacheLimits';
import { WeiboSession } from './WeiboSession';

@ObservedV2
export class ImageCacheUsage {
  @Trace bytes: number = 0;
  @Trace pendingBytes: number = 0;
}
export const imageCacheUsage: ImageCacheUsage = new ImageCacheUsage();
export const imageDiskStorage: ImageDiskStorage = new ImageDiskStorage();

async function validateImage(data: ArrayBuffer): Promise<boolean> {
  return imageDecodeQueue.run<boolean>(async (): Promise<boolean> => {
    let source: image.ImageSource | undefined = undefined;
    try {
      source = image.createImageSource(data);
      const info: image.ImageInfo = await source.getImageInfo();
      if (info.size.width <= 0 || info.size.height <= 0) { return false; }
      const frame: image.PixelMap = await source.createPixelMap({ desiredSize: { width: ImageCacheLimits.VALIDATION_SIDE_PX, height: ImageCacheLimits.VALIDATION_SIDE_PX } });
      await frame.release(); return true;
    } catch (error) { return false; }
    finally { await source?.release(); }
  }, new MediaRequestCancellation(), false);
}

export const imageFileCache: ImageFileCache = new ImageFileCache(imageDiskStorage,
  (url: string, token: MediaRequestCancellation): Promise<ArrayBuffer | undefined> =>
    secureMediaTransport.download(url, ImageCacheLimits.MAX_FILE_BYTES, token), validateImage, imageDownloadQueue);
imageFileCache.onUsageChange = (): void => {
  imageCacheUsage.bytes = imageFileCache.usage(); imageCacheUsage.pendingBytes = imageFileCache.pendingRemoval();
};

export async function imageOffline(): Promise<boolean> {
  try { return (await connection.getDefaultNet()).netId === 0; }
  catch (error) { return false; }
}

export class DecodedImageLease {
  readonly pixelMap: image.PixelMap;
  readonly sourceWidth: number;
  readonly sourceHeight: number;
  readonly animated: boolean;
  readonly bytes: number;
  private file: ImageFileLease | undefined;
  private released: boolean = false;
  private budgetRelease: () => void;
  constructor(pixelMap: image.PixelMap, width: number, height: number, animated: boolean, file: ImageFileLease,
    budgetRelease: () => void = (): void => {}) {
    this.budgetRelease = budgetRelease;
    this.pixelMap = pixelMap; this.sourceWidth = width; this.sourceHeight = height;
    this.animated = animated; this.file = file; this.bytes = pixelMap.getPixelBytesNumber();
  }
  async release(): Promise<void> {
    if (this.released) { return; } this.released = true;
    try { await this.pixelMap.release(); } finally { this.budgetRelease(); await this.file?.release(); this.file = undefined; }
  }
}

class ActiveImageBudget {
  private static bytes: number = 0;
  static reserve(bytes: number): boolean {
    if (ActiveImageBudget.bytes + bytes > ImageCacheLimits.ACTIVE_BYTES) { return false; }
    ActiveImageBudget.bytes += bytes; return true;
  }
  static release(bytes: number): void { ActiveImageBudget.bytes = Math.max(0, ActiveImageBudget.bytes - bytes); }
}

/** 同一两槽解码器服务静态、区域与动图；活动静态图总计 48 MiB，每张最多 16 MiB。 */
export async function decodeImage(url: string, side: number, token: MediaRequestCancellation,
  force: boolean = false, region?: image.Region, preview: boolean = false): Promise<DecodedImageLease | undefined> {
  const generation: number = WeiboSession.generation();
  const file: ImageFileLease | undefined = await imageFileCache.acquire(url, force, token);
  if (file === undefined) { return undefined; }
  let transferred: boolean = false;
  let invalid: boolean = false;
  let result: DecodedImageLease | undefined = undefined;
  try {
    result = await imageDecodeQueue.run<DecodedImageLease | undefined>(async (): Promise<DecodedImageLease | undefined> => {
      let source: image.ImageSource | undefined = undefined;
      let map: image.PixelMap | undefined = undefined;
      let reserved: number = 0;
      try {
        source = image.createImageSource(file.bytes);
        const info: image.ImageInfo = await source.getImageInfo();
        const sourceSize: image.Size = region?.size ?? info.size;
        const scale: number = Math.min(1, Math.max(1, side) / Math.max(sourceSize.width, sourceSize.height),
          Math.sqrt((16 * 1024 * 1024) / (sourceSize.width * sourceSize.height * 4)));
        const options: image.DecodingOptions = {
          desiredSize: { width: Math.max(1, Math.floor(sourceSize.width * scale)),
            height: Math.max(1, Math.floor(sourceSize.height * scale)) },
          desiredPixelFormat: image.PixelMapFormat.RGBA_8888
        };
        if (region !== undefined) { options.desiredRegion = region; options.cropAndScaleStrategy = image.CropAndScaleStrategy.CROP_FIRST; }
        if (token.cancelled || generation !== WeiboSession.generation()) { return undefined; }
        const size: image.Size | undefined = options.desiredSize;
        const estimate: number = size === undefined ? 0 : size.width * size.height * 4;
        if (!preview && !ActiveImageBudget.reserve(estimate)) { return undefined; }
        reserved = preview ? 0 : estimate;
        map = await source.createPixelMap(options);
        const frames: number = await source.getFrameCount();
        if (token.cancelled || generation !== WeiboSession.generation()) { return undefined; }
        const decoded: DecodedImageLease = new DecodedImageLease(map, info.size.width, info.size.height, frames > 1, file,
          (): void => { if (!preview) { ActiveImageBudget.release(estimate); } });
        transferred = true; map = undefined; reserved = 0; file.dropBytes();
        return decoded;
      } catch (error) { invalid = true; return undefined; }
      finally {
        if (reserved > 0) { ActiveImageBudget.release(reserved); }
        await map?.release(); await source?.release();
      }
    }, token, undefined);
  } finally { if (!transferred) { await file.release(); } }
  if (invalid && !force && !token.cancelled && generation === WeiboSession.generation()) {
    await imageFileCache.invalidateKey(file.key);
    return decodeImage(url, side, token, true, region, preview);
  }
  return result;
}
