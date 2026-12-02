import { imageFileCache } from '../service/ImageResources';
import { previewImageCache } from '../service/PreviewImageCache';
import { ImageCacheClearResult } from '../service/ImageFileCache';

export interface ImageCacheSettingsRepository {
  clear(): Promise<ImageCacheClearResult>;
  refreshUsage(): Promise<void>;
}

export function formatImageBytes(bytes: number): string {
  return (Math.max(0, bytes) / (1024 * 1024)).toFixed(1) + ' MB';
}

@ObservedV2
export class ImageCacheSettingsViewModel {
  @Trace clearing: boolean = false;
  @Trace result: ResourceStr = '';
  private readonly repository: ImageCacheSettingsRepository;
  constructor(repository: ImageCacheSettingsRepository = imageFileCache) { this.repository = repository; }
  async refresh(): Promise<void> { await this.repository.refreshUsage(); }
  async clear(): Promise<void> {
    if (this.clearing) { return; }
    this.clearing = true; this.result = '';
    try {
      previewImageCache.clear();
      const result: ImageCacheClearResult = await this.repository.clear();
      this.result = $r('app.string.image_cache_result', formatImageBytes(result.removedBytes),
        formatImageBytes(result.pendingBytes), formatImageBytes(result.failedBytes));
    } catch (error) { this.result = $r('app.string.image_cache_error'); }
    finally { this.clearing = false; }
  }
}
