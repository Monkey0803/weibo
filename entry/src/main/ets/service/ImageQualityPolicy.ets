import { ImageCacheLimits } from '../common/constants/ImageCacheLimits';
import { WeiboPicture } from '../model/WeiboModels';

export class ImageQualityPolicy {
  static tileSide(widthPx: number, heightPx: number): number {
    const longest = Math.max(widthPx, heightPx);
    if (!Number.isFinite(longest) || longest <= 0) { return ImageCacheLimits.TILE_LIMIT_PX; }
    const step = ImageCacheLimits.TILE_STEP_PX;
    return Math.min(ImageCacheLimits.TILE_LIMIT_PX, Math.ceil(longest / step) * step);
  }

  /** 预览大图解码边长按 240px 档位稳定化，避免视口小幅变化造成重复解码与缓存失效。 */
  static previewSide(sidePx: number): number {
    if (!Number.isFinite(sidePx) || sidePx <= 0) { return ImageCacheLimits.PREVIEW_SIDE_MIN_PX; }
    const step: number = ImageCacheLimits.PREVIEW_SIDE_STEP_PX;
    return Math.max(ImageCacheLimits.PREVIEW_SIDE_MIN_PX, Math.ceil(sidePx / step) * step);
  }

  static normalize(value: string): string {
    return value === 'quality' || value === 'economy' ? value : 'balanced';
  }
  static picture(fallback: string, picture?: WeiboPicture): WeiboPicture {
    if (picture !== undefined) { return picture; }
    const result = new WeiboPicture(); result.id = fallback;
    result.thumbnailUrl = fallback; result.screenUrl = fallback; return result;
  }
  static list(picture: WeiboPicture): string { return picture.thumbnailUrl || picture.screenUrl || picture.originalUrl; }
  static preview(picture: WeiboPicture, mode: string): string {
    if (mode === 'quality') { return picture.highestUrl(); }
    return mode === 'economy' ? ImageQualityPolicy.list(picture) : picture.screenUrl || picture.highestUrl();
  }
  static higher(picture: WeiboPicture, current: string): string {
    const highest: string = picture.highestUrl(); return highest !== current ? highest : '';
  }
  static isLong(picture: WeiboPicture): boolean {
    return picture.pixelWidth > 0 && picture.pixelHeight / picture.pixelWidth >= 3;
  }
  static isAnimated(picture: WeiboPicture): boolean {
    return picture.format === 'gif' || /\.gif(?:\?|$)/i.test(picture.highestUrl());
  }
}
