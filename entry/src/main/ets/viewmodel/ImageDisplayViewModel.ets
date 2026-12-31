import { image } from '@kit.ImageKit';
import { decodeImage, DecodedImageLease, imageOffline } from '../service/ImageResources';
import { previewImageCache, PreviewImageLease } from '../service/PreviewImageCache';
import { MediaRequestCancellation } from '../service/MediaRequestCancellation';
import { WeiboSession } from '../service/WeiboSession';

export interface ImageDisplayRepository {
  decode(url: string, side: number, token: MediaRequestCancellation, force: boolean): Promise<DecodedImageLease | undefined>;
  preview(url: string, side: number, token: MediaRequestCancellation, force: boolean): Promise<PreviewImageLease | undefined>;
  peek(url: string, side: number): PreviewImageLease | undefined;
  offline(): Promise<boolean>;
}
class DefaultImageDisplayRepository implements ImageDisplayRepository {
  decode(url: string, side: number, token: MediaRequestCancellation, force: boolean): Promise<DecodedImageLease | undefined> {
    return decodeImage(url, side, token, force);
  }
  preview(url: string, side: number, token: MediaRequestCancellation, force: boolean): Promise<PreviewImageLease | undefined> {
    return previewImageCache.acquire(url, side, token, force);
  }
  peek(url: string, side: number): PreviewImageLease | undefined { return previewImageCache.peek(url, side); }
  offline(): Promise<boolean> { return imageOffline(); }
}

@ObservedV2
export class ImageDisplayViewModel {
  @Trace pixelMap: image.PixelMap | undefined = undefined;
  @Trace previewMap: image.PixelMap | undefined = undefined;
  @Trace loading: boolean = false;
  @Trace failed: boolean = false;
  @Trace offline: boolean = false;
  @Trace pixelWidth: number = 0;
  @Trace pixelHeight: number = 0;
  @Trace animated: boolean = false;
  private readonly repository: ImageDisplayRepository;
  private token: MediaRequestCancellation = new MediaRequestCancellation();
  private displayed: DecodedImageLease | PreviewImageLease | undefined = undefined;
  private placeholder: PreviewImageLease | undefined = undefined;
  constructor(repository: ImageDisplayRepository = new DefaultImageDisplayRepository()) { this.repository = repository; }

  stop(): void {
    this.token.cancel(); this.pixelMap = undefined; this.previewMap = undefined;
    const displayed = this.displayed; this.displayed = undefined;
    const placeholder = this.placeholder; this.placeholder = undefined;
    displayed?.release(); placeholder?.release(); this.loading = false;
  }

  async load(url: string, side: number, small: boolean, previewUrl: string = '', force: boolean = false): Promise<void> {
    this.stop();
    const token = new MediaRequestCancellation(); this.token = token;
    const generation: number = WeiboSession.generation();
    this.failed = false; this.offline = false;
    // 解码内存缓存命中时直接显示，不进入 loading 状态。
    const hit: PreviewImageLease | undefined = small && !force ? this.repository.peek(url, side) : undefined;
    if (hit !== undefined) { this.show(hit); return; }
    this.loading = true;
    this.placeholder = this.repository.peek(previewUrl || url, 0);
    this.previewMap = this.placeholder?.pixelMap;
    if (previewUrl.length > 0 && previewUrl !== url && this.placeholder === undefined) {
      this.loadPlaceholder(previewUrl, token, generation);
    }
    const decoded: DecodedImageLease | PreviewImageLease | undefined = small
      ? await this.repository.preview(url, side, token, force) : await this.repository.decode(url, side, token, force);
    if (token.cancelled || generation !== WeiboSession.generation()) { decoded?.release(); return; }
    this.loading = false;
    if (decoded !== undefined) {
      this.show(decoded);
    } else {
      this.failed = true;
      const offline: boolean = await this.repository.offline();
      if (!token.cancelled && generation === WeiboSession.generation()) { this.offline = offline; }
    }
  }

  private show(decoded: DecodedImageLease | PreviewImageLease): void {
    this.displayed = decoded; this.pixelMap = decoded.pixelMap;
    if (decoded instanceof DecodedImageLease) {
      this.pixelWidth = decoded.sourceWidth; this.pixelHeight = decoded.sourceHeight;
    } else { this.pixelWidth = decoded.pixelWidth; this.pixelHeight = decoded.pixelHeight; }
    this.animated = decoded.animated;
    // 占位与主图不是同一张时暂不释放，由视图在新图绘制完成后调用 releasePlaceholder，
    // 避免小图切换到大图时出现空白帧。
    if (this.previewMap === undefined || this.previewMap === decoded.pixelMap) { this.clearPlaceholder(); }
  }

  /** 视图确认新图已渲染后释放占位；主图尚未就绪时忽略，保持原占位显示。 */
  releasePlaceholder(): void {
    if (this.pixelMap === undefined) { return; }
    this.clearPlaceholder();
  }

  private clearPlaceholder(): void {
    const placeholder = this.placeholder;
    this.placeholder = undefined; this.previewMap = undefined;
    placeholder?.release();
  }

  private async loadPlaceholder(url: string, token: MediaRequestCancellation, generation: number): Promise<void> {
    const preview: PreviewImageLease | undefined = await this.repository.preview(url, 720, token, false);
    if (token.cancelled || generation !== WeiboSession.generation() || this.pixelMap !== undefined) { preview?.release(); return; }
    this.placeholder?.release(); this.placeholder = preview; this.previewMap = preview?.pixelMap;
  }
}
