import { describe, it, expect } from '@ohos/hypium';
import { ImageDisplayRepository, ImageDisplayViewModel } from '../../../main/ets/viewmodel/ImageDisplayViewModel';
import { PreviewImageLease } from '../../../main/ets/service/PreviewImageCache';
import { DecodedImageLease } from '../../../main/ets/service/ImageResources';
import { MediaRequestCancellation } from '../../../main/ets/service/MediaRequestCancellation';

class FakeDisplayRepository implements ImageDisplayRepository {
  hit: PreviewImageLease | undefined = undefined;
  hitSide: number = 0;
  previewCalls: number = 0;
  decodeCalls: number = 0;

  async decode(_url: string, _side: number, _token: MediaRequestCancellation,
    _force: boolean): Promise<DecodedImageLease | undefined> {
    this.decodeCalls++;
    return undefined;
  }

  async preview(_url: string, _side: number, _token: MediaRequestCancellation,
    _force: boolean): Promise<PreviewImageLease | undefined> {
    this.previewCalls++;
    return undefined;
  }

  peek(url: string, side: number): PreviewImageLease | undefined {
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
  });
}
