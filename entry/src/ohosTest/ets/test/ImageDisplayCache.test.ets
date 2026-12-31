import { describe, it, expect } from '@ohos/hypium';
import { image } from '@kit.ImageKit';
import { ImageDisplayRepository, ImageDisplayViewModel } from '../../../main/ets/viewmodel/ImageDisplayViewModel';
import { PreviewImageLease } from '../../../main/ets/service/PreviewImageCache';
import { DecodedImageLease } from '../../../main/ets/service/ImageResources';
import { MediaRequestCancellation } from '../../../main/ets/service/MediaRequestCancellation';

class FakeDisplayRepository implements ImageDisplayRepository {
  hit: PreviewImageLease | undefined = undefined;
  hitSide: number = 0;
  previewCalls: number = 0;
  decodeCalls: number = 0;
  previewResult: PreviewImageLease | undefined = undefined;
  deferPreview: boolean = false;
  pendingResolve: ((value: PreviewImageLease | undefined) => void) | undefined = undefined;
  placeholders: Map<string, PreviewImageLease> = new Map<string, PreviewImageLease>();

  async decode(_url: string, _side: number, _token: MediaRequestCancellation,
    _force: boolean): Promise<DecodedImageLease | undefined> {
    this.decodeCalls++;
    return undefined;
  }

  async preview(_url: string, _side: number, _token: MediaRequestCancellation,
    _force: boolean): Promise<PreviewImageLease | undefined> {
    this.previewCalls++;
    if (this.deferPreview) {
      return new Promise<PreviewImageLease | undefined>((resolve): void => {
        this.pendingResolve = resolve;
      });
    }
    return this.previewResult;
  }

  peek(url: string, side: number): PreviewImageLease | undefined {
    const placeholder: PreviewImageLease | undefined = this.placeholders.get(url);
    if (placeholder !== undefined) { return placeholder; }
    if (this.hit === undefined || url !== 'https://example.com/a.jpg' || side > this.hitSide) { return undefined; }
    return this.hit;
  }

  async offline(): Promise<boolean> {
    return true;
  }
}

function lease(width: number, height: number, onRelease: () => void): PreviewImageLease {
  return new PreviewImageLease(undefined, false, width, height, onRelease);
}

function pixelLease(pixelMap: image.PixelMap, width: number, height: number, onRelease: () => void): PreviewImageLease {
  return new PreviewImageLease(pixelMap, false, width, height, onRelease);
}

async function createPixel(): Promise<image.PixelMap> {
  return image.createPixelMap(new ArrayBuffer(16),
    { size: { width: 2, height: 2 }, pixelFormat: image.PixelMapFormat.RGBA_8888 });
}

export default function imageDisplayCacheTest(): void {
  describe('ImageDisplayViewModel', (): void => {
    it('cache_hit_displays_without_loading_or_decode', 0, async (): Promise<void> => {
      const repository: FakeDisplayRepository = new FakeDisplayRepository();
      let released: number = 0;
      repository.hit = lease(1080, 720, (): void => { released++; });
      repository.hitSide = 720;
      const vm: ImageDisplayViewModel = new ImageDisplayViewModel(repository);
      const pending: Promise<void> = vm.load('https://example.com/a.jpg', 720, true, '');
      expect(vm.loading).assertFalse();
      expect(vm.failed).assertFalse();
      expect(vm.pixelWidth).assertEqual(1080);
      expect(vm.pixelHeight).assertEqual(720);
      await pending;
      expect(repository.previewCalls).assertEqual(0);
      expect(repository.decodeCalls).assertEqual(0);
      vm.stop();
      expect(released).assertEqual(1);
    });

    it('smaller_cached_side_misses_and_shows_loading_until_settled', 0, async (): Promise<void> => {
      const repository: FakeDisplayRepository = new FakeDisplayRepository();
      repository.hit = lease(480, 320, (): void => {});
      repository.hitSide = 480;
      const vm: ImageDisplayViewModel = new ImageDisplayViewModel(repository);
      const pending: Promise<void> = vm.load('https://example.com/a.jpg', 720, true, '');
      expect(vm.loading).assertTrue();
      await pending;
      expect(repository.previewCalls).assertEqual(1);
      expect(vm.loading).assertFalse();
      expect(vm.failed).assertTrue();
      expect(vm.offline).assertTrue();
    });

    it('force_retry_and_large_decode_skip_preview_cache_peek', 0, async (): Promise<void> => {
      const repository: FakeDisplayRepository = new FakeDisplayRepository();
      repository.hit = lease(1080, 720, (): void => {});
      repository.hitSide = 2400;
      const vm: ImageDisplayViewModel = new ImageDisplayViewModel(repository);
      await vm.load('https://example.com/a.jpg', 720, true, '', true);
      expect(repository.previewCalls).assertEqual(1);
      expect(repository.decodeCalls).assertEqual(0);
      await vm.load('https://example.com/a.jpg', 720, false, '');
      expect(repository.decodeCalls).assertEqual(1);
      expect(repository.previewCalls).assertEqual(1);
    });

    it('placeholder_stays_until_view_releases_after_main_shown', 0, async (): Promise<void> => {
      const placeholderMap: image.PixelMap = await createPixel();
      const mainMap: image.PixelMap = await createPixel();
      const repository: FakeDisplayRepository = new FakeDisplayRepository();
      let placeholderReleased: number = 0;
      let mainReleased: number = 0;
      repository.placeholders.set('https://example.com/t.jpg',
        pixelLease(placeholderMap, 90, 120, (): void => { placeholderReleased++; }));
      repository.previewResult = pixelLease(mainMap, 1080, 720, (): void => { mainReleased++; });
      const vm: ImageDisplayViewModel = new ImageDisplayViewModel(repository);
      await vm.load('https://example.com/a.jpg', 720, true, 'https://example.com/t.jpg');
      expect(vm.pixelMap === mainMap).assertTrue();
      expect(vm.previewMap === placeholderMap).assertTrue();
      expect(placeholderReleased).assertEqual(0);
      vm.releasePlaceholder();
      expect(vm.previewMap === undefined).assertTrue();
      expect(placeholderReleased).assertEqual(1);
      expect(vm.pixelMap === mainMap).assertTrue();
      vm.stop();
      expect(mainReleased).assertEqual(1);
      await placeholderMap.release();
      await mainMap.release();
    });

    it('placeholder_release_ignored_before_main_ready', 0, async (): Promise<void> => {
      const placeholderMap: image.PixelMap = await createPixel();
      const mainMap: image.PixelMap = await createPixel();
      const repository: FakeDisplayRepository = new FakeDisplayRepository();
      let placeholderReleased: number = 0;
      repository.placeholders.set('https://example.com/t.jpg',
        pixelLease(placeholderMap, 90, 120, (): void => { placeholderReleased++; }));
      repository.deferPreview = true;
      const vm: ImageDisplayViewModel = new ImageDisplayViewModel(repository);
      const pending: Promise<void> = vm.load('https://example.com/a.jpg', 720, true, 'https://example.com/t.jpg');
      expect(vm.previewMap === placeholderMap).assertTrue();
      vm.releasePlaceholder();
      expect(vm.previewMap === placeholderMap).assertTrue();
      expect(placeholderReleased).assertEqual(0);
      repository.pendingResolve?.(pixelLease(mainMap, 1080, 720, (): void => {}));
      await pending;
      expect(vm.pixelMap === mainMap).assertTrue();
      expect(vm.previewMap === placeholderMap).assertTrue();
      vm.releasePlaceholder();
      expect(vm.previewMap === undefined).assertTrue();
      expect(placeholderReleased).assertEqual(1);
      vm.stop();
      await placeholderMap.release();
      await mainMap.release();
    });

    it('same_pixel_placeholder_released_immediately', 0, async (): Promise<void> => {
      const sharedMap: image.PixelMap = await createPixel();
      const repository: FakeDisplayRepository = new FakeDisplayRepository();
      let placeholderReleased: number = 0;
      repository.placeholders.set('https://example.com/t.jpg',
        pixelLease(sharedMap, 90, 120, (): void => { placeholderReleased++; }));
      repository.previewResult = pixelLease(sharedMap, 1080, 720, (): void => {});
      const vm: ImageDisplayViewModel = new ImageDisplayViewModel(repository);
      await vm.load('https://example.com/a.jpg', 720, true, 'https://example.com/t.jpg');
      expect(vm.pixelMap === sharedMap).assertTrue();
      expect(vm.previewMap === undefined).assertTrue();
      expect(placeholderReleased).assertEqual(1);
      vm.stop();
      await sharedMap.release();
    });
  });
}
