import { image } from '@kit.ImageKit';
import { decodeImage, DecodedImageLease } from './ImageResources';
import { MediaRequestCancellation } from './MediaRequestCancellation';
import { ImageCacheLimits } from '../common/constants/ImageCacheLimits';
import { WeiboSession } from './WeiboSession';

class PreviewEntry {
  readonly decoded: DecodedImageLease;
  holds: number = 0;
  expired: boolean = false;
  readonly side: number;
  constructor(decoded: DecodedImageLease, side: number) { this.decoded = decoded; this.side = side; }
}

export class PreviewImageLease {
  readonly pixelMap: image.PixelMap | undefined;
  readonly animated: boolean;
  readonly pixelWidth: number;
  readonly pixelHeight: number;
  private releaseAction: (() => void) | undefined;
  constructor(pixelMap: image.PixelMap | undefined, animated: boolean, pixelWidth: number, pixelHeight: number,
    release: () => void) {
    this.pixelMap = pixelMap; this.animated = animated;
    this.pixelWidth = pixelWidth; this.pixelHeight = pixelHeight; this.releaseAction = release;
  }
  release(): void { const action = this.releaseAction; this.releaseAction = undefined; action?.(); }
}

/** 24 MiB 解码预览缓存。租约持有期间，即使清理/淘汰也不释放 PixelMap。 */
export class PreviewImageCache {
  private entries: Map<string, PreviewEntry> = new Map();
  private generation: number = -1;
  private revision: number = 0;

  clear(): void {
    this.revision++;
    this.entries.forEach((entry: PreviewEntry): void => {
      entry.expired = true;
      if (entry.holds === 0) { entry.decoded.release().catch((): void => {}); }
    });
    this.entries.clear();
  }

  private lease(key: string, entry: PreviewEntry): PreviewImageLease {
    entry.holds++; this.entries.delete(key); this.entries.set(key, entry);
    this.trim();
    return new PreviewImageLease(entry.decoded.pixelMap, entry.decoded.animated,
      entry.decoded.sourceWidth, entry.decoded.sourceHeight, (): void => {
      entry.holds = Math.max(0, entry.holds - 1);
      if (entry.expired && entry.holds === 0) { entry.decoded.release().catch((): void => {}); }
      this.trim();
    });
  }

  /** side 大于 0 时只命中解码边长不小于请求的条目，与 acquire 的复用条件一致。 */
  peek(url: string, side: number = 0): PreviewImageLease | undefined {
    this.checkGeneration();
    const entry: PreviewEntry | undefined = this.entries.get(url);
    if (entry === undefined || entry.side < side) { return undefined; }
    return this.lease(url, entry);
  }

  private checkGeneration(): void {
    if (this.generation !== WeiboSession.generation()) {
      this.clear(); this.generation = WeiboSession.generation();
    }
  }

  async acquire(url: string, side: number, token: MediaRequestCancellation, force: boolean = false): Promise<PreviewImageLease | undefined> {
    this.checkGeneration();
    const cached = this.entries.get(url);
    if (cached !== undefined && cached.side >= side) { return this.lease(url, cached); }
    const revision: number = this.revision;
    const decoded: DecodedImageLease | undefined = await decodeImage(url, side, token, force, undefined, true);
    if (decoded === undefined) { return undefined; }
    if (token.cancelled || revision !== this.revision) { await decoded.release(); return undefined; }
    const existing: PreviewEntry | undefined = this.entries.get(url);
    if (existing && existing.side >= side) {
      const lease = this.lease(url, existing);
      decoded.release().catch((): void => {});
      return lease;
    }
    if (existing) {
      existing.expired = true;
      if (existing.holds === 0) { existing.decoded.release().catch((): void => {}); }
    }
    const entry = new PreviewEntry(decoded, side);
    return this.lease(url, entry);
  }

  private trim(): void {
    let total: number = 0;
    this.entries.forEach((entry: PreviewEntry): void => { total += entry.decoded.bytes; });
    const keys: string[] = Array.from(this.entries.keys());
    for (let index: number = 0; index < keys.length && total > ImageCacheLimits.PREVIEW_BYTES; index++) {
      const entry: PreviewEntry | undefined = this.entries.get(keys[index]);
      if (entry !== undefined && entry.holds === 0) {
        this.entries.delete(keys[index]); total -= entry.decoded.bytes;
        entry.expired = true; entry.decoded.release().catch((): void => {});
      }
    }
  }
}
export const previewImageCache: PreviewImageCache = new PreviewImageCache();
