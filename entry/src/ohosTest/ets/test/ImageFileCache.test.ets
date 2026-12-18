import { MediaRequestCancellation } from '../../../main/ets/service/MediaRequestCancellation';
import { describe, it, expect } from '@ohos/hypium';
import { ImageFileCache, ImageCacheStorage, ImageCacheRecord } from '../../../main/ets/service/ImageFileCache';

class MemoryImages implements ImageCacheStorage {
  files: Map<string, ArrayBuffer> = new Map();
  failWrites: boolean = false;
  failRemove: boolean = false;
  async key(scope: string, url: string): Promise<string> { return scope + '_' + url; }
  async list(): Promise<ImageCacheRecord[]> {
    const records: ImageCacheRecord[] = [];
    this.files.forEach((data: ArrayBuffer, key: string): void => { records.push(new ImageCacheRecord(key, data.byteLength, 0)); });
    return records;
  }
  async read(key: string): Promise<ArrayBuffer | undefined> { return this.files.get(key); }
  async write(key: string, data: ArrayBuffer): Promise<void> {
    if (this.failWrites) { throw new Error('full'); }
    this.files.set(key, data);
  }
  async remove(key: string): Promise<void> {
    if (this.failRemove) { throw new Error('locked'); }
    this.files.delete(key);
  }
  async touch(_key: string): Promise<void> {}
}

export default function imageFileCacheTest(): void {
  describe('ImageFileCache', (): void => {
    it('disk_hit_survives_service_restart_without_network', 0, async (): Promise<void> => {
      const storage = new MemoryImages();
      let calls: number = 0;
      const download = async (): Promise<ArrayBuffer | undefined> => { calls++; return new ArrayBuffer(8); };
      const validate = async (data: ArrayBuffer): Promise<boolean> => data.byteLength > 0;
      const first = new ImageFileCache(storage, download, validate);
      first.setScope('a');
      (await first.acquire('url'))?.release();
      const second = new ImageFileCache(storage, download, validate);
      second.setScope('a');
      const cached = await second.acquire('url');
      expect(second.stats.hits).assertEqual(1);
      expect(second.stats.downloads).assertEqual(0);
      expect(cached?.bytes.byteLength).assertEqual(8);
      expect(calls).assertEqual(1);
      cached?.release();
    });
    it('concurrent_consumers_share_download_and_clear_defers_held_file', 0, async (): Promise<void> => {
      const storage = new MemoryImages();
      let calls: number = 0;
      const cache = new ImageFileCache(storage, async (): Promise<ArrayBuffer> => { calls++; return new ArrayBuffer(4); },
        async (): Promise<boolean> => true);
      cache.setScope('a');
      const results = await Promise.all([cache.acquire('u'), cache.acquire('u')]);
      expect(calls).assertEqual(1);
      expect(cache.stats.downloads).assertEqual(1);
      expect(cache.stats.shared).assertEqual(1);
      const cleared = await cache.clear();
      expect(cleared.pendingBytes).assertEqual(4);
      expect(storage.files.size).assertEqual(1);
      await results[0]?.release();
      expect(storage.files.size).assertEqual(1);
      await results[1]?.release();
      expect(storage.files.size).assertEqual(0);
    });
    it('failure_suppression_manual_retry_and_scope_isolation', 0, async (): Promise<void> => {
      let calls: number = 0;
      const cache = new ImageFileCache(new MemoryImages(), async (): Promise<undefined> => { calls++; return undefined; },
        async (): Promise<boolean> => true);
      cache.setScope('a');
      await cache.acquire('u'); await cache.acquire('u');
      expect(calls).assertEqual(1);
      await cache.acquire('u', true);
      expect(calls).assertEqual(2);
      cache.setScope('b'); await cache.acquire('u');
      expect(calls).assertEqual(3);
    });
    it('corrupt_file_is_removed_and_downloaded_only_once', 0, async (): Promise<void> => {
      const storage = new MemoryImages(); storage.files.set('a_u', new ArrayBuffer(0));
      let calls: number = 0;
      const cache = new ImageFileCache(storage, async (): Promise<ArrayBuffer> => { calls++; return new ArrayBuffer(4); },
        async (data: ArrayBuffer): Promise<boolean> => data.byteLength > 0);
      cache.setScope('a'); const result = await cache.acquire('u');
      expect(result?.bytes.byteLength).assertEqual(4); expect(calls).assertEqual(1);
      await result?.release();
    });
    it('clear_invalidates_inflight_download_without_repopulation', 0, async (): Promise<void> => {
      let finish: (data: ArrayBuffer) => void = (): void => {};
      let started: () => void = (): void => {};
      const ready = new Promise<void>((resolve): void => { started = resolve; });
      const storage = new MemoryImages();
      const cache = new ImageFileCache(storage, (): Promise<ArrayBuffer> => new Promise<ArrayBuffer>((resolve): void => {
        finish = resolve; started();
      }), async (): Promise<boolean> => true);
      cache.setScope('a'); const work = cache.acquire('u'); await ready;
      await cache.clear(); finish(new ArrayBuffer(4));
      expect(await work).assertUndefined(); expect(storage.files.size).assertEqual(0);
    });
    it('disk_full_does_not_prevent_display_and_disabled_cache_still_reads', 0, async (): Promise<void> => {
      const storage = new MemoryImages(); storage.failWrites = true;
      const cache = new ImageFileCache(storage, async (): Promise<ArrayBuffer> => new ArrayBuffer(4),
        async (): Promise<boolean> => true);
      cache.setScope('a'); const result = await cache.acquire('u');
      expect(result?.bytes.byteLength).assertEqual(4); expect(storage.files.size).assertEqual(0);
      await result?.release(); storage.files.set('a_v', new ArrayBuffer(6));
      cache.configure(false, 100); expect((await cache.acquire('v'))?.bytes.byteLength).assertEqual(6);
    });
    it('quota_evicts_unheld_lru_and_remove_failure_is_reported', 0, async (): Promise<void> => {
      const storage = new MemoryImages();
      const cache = new ImageFileCache(storage, async (): Promise<ArrayBuffer> => new ArrayBuffer(4),
        async (): Promise<boolean> => true);
      cache.setScope('a'); cache.configure(true, 5);
      await (await cache.acquire('one'))?.release(); await (await cache.acquire('two'))?.release();
      expect(storage.files.size).assertEqual(1); expect(storage.files.has('a_two')).assertTrue();
      storage.failRemove = true; expect((await cache.clear()).failedBytes).assertEqual(4);
    });
    it('higher_quality_cached_file_satisfies_smaller_request_without_network', 0, async (): Promise<void> => {
      const storage = new MemoryImages(); let calls: number = 0;
      const cache = new ImageFileCache(storage, async (): Promise<ArrayBuffer> => { calls++; return new ArrayBuffer(10); },
        async (): Promise<boolean> => true);
      cache.setScope('a'); cache.registerVariants(['high', 'low']);
      await (await cache.acquire('high'))?.release();
      const low = await cache.acquire('low');
      expect(low?.bytes.byteLength).assertEqual(10); expect(calls).assertEqual(1); await low?.release();
    });
    it('scope_switch_discards_late_response', 0, async (): Promise<void> => {
      let finish: (data: ArrayBuffer) => void = (): void => {};
      let started: () => void = (): void => {};
      const ready = new Promise<void>((resolve): void => { started = resolve; });
      const storage = new MemoryImages();
      const cache = new ImageFileCache(storage, (): Promise<ArrayBuffer> => new Promise<ArrayBuffer>((resolve): void => {
        finish = resolve; started();
      }), async (): Promise<boolean> => true);
      cache.setScope('a'); const work = cache.acquire('u'); await ready;
      cache.setScope('b'); finish(new ArrayBuffer(4));
      expect(await work).assertUndefined(); expect(storage.files.size).assertEqual(0);
    });
    it('dropping_compressed_payload_keeps_file_pin_until_display_release', 0, async (): Promise<void> => {
      const storage = new MemoryImages();
      const cache = new ImageFileCache(storage, async (): Promise<ArrayBuffer> => new ArrayBuffer(8),
        async (): Promise<boolean> => true);
      cache.setScope('a'); const lease = await cache.acquire('u');
      lease?.dropBytes(); expect(lease?.bytes.byteLength).assertEqual(0);
      expect((await cache.clear()).pendingBytes).assertEqual(8); expect(storage.files.size).assertEqual(1);
      await lease?.release(); expect(storage.files.size).assertEqual(0);
    });
    it('new_consumer_does_not_join_cancelled_inflight_task', 0, async (): Promise<void> => {
      let calls: number = 0;
      let finish: (bytes: ArrayBuffer) => void = (): void => {};
      let started: () => void = (): void => {};
      const ready = new Promise<void>((resolve): void => { started = resolve; });
      const cache = new ImageFileCache(new MemoryImages(), (): Promise<ArrayBuffer> => {
        calls++;
        if (calls > 1) { return Promise.resolve(new ArrayBuffer(8)); }
        return new Promise<ArrayBuffer>((resolve): void => { finish = resolve; started(); });
      }, async (): Promise<boolean> => true);
      cache.setScope('a'); const token = new MediaRequestCancellation();
      const first = cache.acquire('u', false, token); await ready; token.cancel(); await first;
      const second = cache.acquire('u');
      for (let index: number = 0; index < 12; index++) { await Promise.resolve(); }
      expect(calls).assertEqual(2); finish(new ArrayBuffer(4));
      const lease = await second; expect(lease?.bytes.byteLength).assertEqual(8); await lease?.release();
    });
    it('usage_refresh_handles_system_eviction_without_stale_bytes', 0, async (): Promise<void> => {
      const storage = new MemoryImages();
      const cache = new ImageFileCache(storage, async (): Promise<ArrayBuffer> => new ArrayBuffer(8),
        async (): Promise<boolean> => true);
      cache.setScope('a'); await (await cache.acquire('u'))?.release(); expect(cache.usage()).assertEqual(8);
      storage.files.delete('a_u'); await cache.refreshUsage(); expect(cache.usage()).assertEqual(0);
    });
  });
}
