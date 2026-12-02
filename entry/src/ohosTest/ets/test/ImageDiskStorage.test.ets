import { describe, it, expect } from '@ohos/hypium';
import { abilityDelegatorRegistry } from '@kit.TestKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { image } from '@kit.ImageKit';
import { ImageDiskStorage } from '../../../main/ets/service/ImageDiskStorage';
import { ImageFileCache } from '../../../main/ets/service/ImageFileCache';

export default function imageDiskStorageTest(): void {
  describe('ImageDiskStorage', (): void => {
    it('real_disk_restart_zero_network_and_native_decoder', 0, async (): Promise<void> => {
      const context = abilityDelegatorRegistry.getAbilityDelegator().getAppContext();
      const root: string = context.cacheDir + '/image-cache-regression';
      if (!await fs.access(root)) { await fs.mkdir(root); }
      const storage = new ImageDiskStorage(); storage.initialize(root);
      let calls: number = 0;
      const png: Uint8Array = new util.Base64Helper().decodeSync(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aRZkAAAAASUVORK5CYII=');
      const download = async (): Promise<ArrayBuffer> => { calls++; return png.buffer; };
      const validate = async (bytes: ArrayBuffer): Promise<boolean> => {
        const source = image.createImageSource(bytes);
        try { return (await source.getImageInfo()).size.width === 1; } finally { await source.release(); }
      };
      const first = new ImageFileCache(storage, download, validate); first.setScope('regression');
      await (await first.acquire('https://example.com/image?full=query'))?.release();
      const restartedStorage = new ImageDiskStorage(); restartedStorage.initialize(root);
      const second = new ImageFileCache(restartedStorage, download, validate); second.setScope('regression');
      const lease = await second.acquire('https://example.com/image?full=query');
      expect(lease?.bytes.byteLength).assertEqual(png.byteLength); expect(calls).assertEqual(1);
      const records = await restartedStorage.list();
      expect(records.length).assertEqual(1); expect(records[0].key.includes('example')).assertFalse();
      const source = image.createImageSource(lease?.bytes ?? new ArrayBuffer(0));
      try {
        const map = await source.createPixelMap({ desiredSize: { width: 1, height: 1 } });
        expect((await map.getImageInfo()).size.width).assertEqual(1); await map.release();
      } finally { await source.release(); await lease?.release(); await second.clear(); }
      await fs.rmdir(root + '/weibo-images-v1'); await fs.rmdir(root);
    });
  });
}
