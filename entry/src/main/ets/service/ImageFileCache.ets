import { MediaRequestCancellation } from './MediaRequestCancellation';
import { ImageCacheLimits } from '../common/constants/ImageCacheLimits';
import { ImageWorkQueue } from './ImageWorkQueue';

export class ImageCacheRecord {
  readonly key: string;
  readonly bytes: number;
  used: number;
  holds: number = 0;
  removed: boolean = false;
  constructor(key: string, bytes: number, used: number) { this.key = key; this.bytes = bytes; this.used = used; }
}

export interface ImageCacheStorage {
  key(scope: string, url: string): Promise<string>;
  list(): Promise<ImageCacheRecord[]>;
  read(key: string): Promise<ArrayBuffer | undefined>;
  write(key: string, data: ArrayBuffer): Promise<void>;
  remove(key: string): Promise<void>;
  touch(key: string): Promise<void>;
}

export class ImageCacheClearResult {
  removedBytes: number = 0;
  pendingBytes: number = 0;
  failedBytes: number = 0;
}

export class ImageFileLease {
  bytes: ArrayBuffer;
  readonly key: string;
  private releaseAction: (() => Promise<void>) | undefined;
  constructor(bytes: ArrayBuffer, release: () => Promise<void>, key: string = '') {
    this.bytes = bytes; this.releaseAction = release; this.key = key;
  }
  dropBytes(): void { this.bytes = new ArrayBuffer(0); }
  async release(): Promise<void> {
    this.dropBytes();
    const action = this.releaseAction; this.releaseAction = undefined;
    await action?.();
  }
}

class ImageFileTask {
  readonly token: MediaRequestCancellation = new MediaRequestCancellation();
  promise: Promise<ArrayBuffer | undefined> = Promise.resolve(undefined);
  consumers: number = 0;
}

/** 可替换文件/下载边界。只保存完整压缩文件，不把敏感 URL 写入索引。 */
@ObservedV2
export class ImageAccessStats {
  @Trace hits: number = 0;
  @Trace downloads: number = 0;
  @Trace shared: number = 0;

  reset(): void { this.hits = 0; this.downloads = 0; this.shared = 0; }
}

export class ImageFileCache {
  readonly stats: ImageAccessStats = new ImageAccessStats();
  private readonly storage: ImageCacheStorage;
  private readonly download: (url: string, token: MediaRequestCancellation) => Promise<ArrayBuffer | undefined>;
  private readonly validate: (data: ArrayBuffer) => Promise<boolean>;
  private readonly queue: ImageWorkQueue;
  private scope: string = 'guest';
  private epoch: number = 0;
  private enabled: boolean = true;
  private limit: number = 300 * 1024 * 1024;
  private ready: Promise<void> | undefined = undefined;
  private records: Map<string, ImageCacheRecord> = new Map();
  private pending: Map<string, ImageFileTask> = new Map();
  private failed: Map<string, number> = new Map();
  private variants: Map<string, string[]> = new Map();
  private identities: Map<string, string> = new Map();
  private mutation: Promise<void> = Promise.resolve();
  onUsageChange: () => void = (): void => {};

  constructor(storage: ImageCacheStorage,
    download: (url: string, token: MediaRequestCancellation) => Promise<ArrayBuffer | undefined>,
    validate: (data: ArrayBuffer) => Promise<boolean>, queue: ImageWorkQueue = new ImageWorkQueue()) {
    this.storage = storage; this.download = download; this.validate = validate; this.queue = queue;
  }

  setScope(scope: string): void {
    if (scope === this.scope) { return; }
    this.scope = scope; this.stats.reset(); this.invalidate();
  }

  registerVariants(urls: string[], identity: string = ''): void {
    const valid: string[] = urls.filter((url: string, index: number): boolean => url.length > 0 && urls.indexOf(url) === index);
    if (this.variants.size > 512) { this.variants.clear(); this.identities.clear(); }
    valid.forEach((url: string, index: number): void => {
      this.variants.set(url, valid.slice(0, index));
      if (identity.length > 0) { this.identities.set(url, JSON.stringify(['picture', identity, urls.indexOf(url).toString()])); }
    });
  }

  private hold(key: string, data: ArrayBuffer): ImageFileLease {
    const record: ImageCacheRecord | undefined = this.records.get(key);
    const retained: boolean = record !== undefined && !record.removed;
    if (record !== undefined && retained) { record.holds++; record.used = Date.now(); }
    return new ImageFileLease(data, async (): Promise<void> => {
      if (record === undefined || !retained) { return; }
      await this.serial(async (): Promise<void> => {
        record.holds = Math.max(0, record.holds - 1);
        if (record.removed && record.holds === 0) { await this.remove(record); }
        await this.evict(0); this.onUsageChange();
      });
    }, key);
  }

  async invalidateUrl(url: string): Promise<void> {
    const key: string = await this.storage.key(this.scope, this.identities.get(url) ?? url);
    await this.invalidateKey(key);
  }

  async invalidateKey(key: string): Promise<void> {
    await this.serial(async (): Promise<void> => {
      const record: ImageCacheRecord | undefined = this.records.get(key);
      if (record !== undefined) { record.removed = true; if (record.holds === 0) { await this.remove(record); } }
    });
  }

  configure(enabled: boolean, bytes: number): void {
    this.enabled = enabled; this.limit = Math.max(0, bytes);
    this.serial(async (): Promise<void> => { await this.initialize(); await this.evict(0); }).catch((): void => {});
  }

  private initialize(): Promise<void> {
    if (this.ready === undefined) {
      this.ready = this.storage.list().then((records: ImageCacheRecord[]): void => {
        records.forEach((record: ImageCacheRecord): void => { this.records.set(record.key, record); });
        this.onUsageChange();
      }).catch((): void => {});
    }
    return this.ready;
  }

  private serial<T>(work: () => Promise<T>): Promise<T> {
    const next: Promise<T> = this.mutation.then(work);
    this.mutation = next.then((): void => {}, (): void => {});
    return next;
  }

  usage(): number {
    let total: number = 0;
    this.records.forEach((record: ImageCacheRecord): void => { total += record.bytes; });
    return total;
  }

  pendingRemoval(): number {
    let total: number = 0;
    this.records.forEach((record: ImageCacheRecord): void => { if (record.removed) { total += record.bytes; } });
    return total;
  }

  async refreshUsage(): Promise<void> {
    await this.initialize();
    await this.serial(async (): Promise<void> => { await this.reconcile(); this.onUsageChange(); });
  }

  private async reconcile(): Promise<void> {
    try {
      const disk: ImageCacheRecord[] = await this.storage.list();
      const present: Set<string> = new Set<string>();
      disk.forEach((record: ImageCacheRecord): void => {
        present.add(record.key);
        if (!this.records.has(record.key)) { this.records.set(record.key, record); }
      });
      const keys: string[] = Array.from(this.records.keys());
      keys.forEach((key: string): void => { if (!present.has(key)) { this.records.delete(key); } });
    } catch (error) { /* Retain known usage if inspection itself fails; clear reports removal errors. */ }
  }

  async acquire(url: string, force: boolean = false, token: MediaRequestCancellation = new MediaRequestCancellation(),
    priority: number = 0): Promise<ImageFileLease | undefined> {
    const epoch: number = this.epoch;
    const scope: string = this.scope;
    await this.initialize();
    const key: string = await this.storage.key(scope, this.identities.get(url) ?? url);
    if (epoch !== this.epoch || token.cancelled || url.length === 0) { return undefined; }
    const higher: string[] = this.variants.get(url) ?? [];
    for (let index: number = 0; index < higher.length; index++) {
      const higherKey: string = await this.storage.key(scope, this.identities.get(higher[index]) ?? higher[index]);
      if (epoch !== this.epoch || token.cancelled) { return undefined; }
      const found: ImageFileLease | undefined = await this.serial(async (): Promise<ImageFileLease | undefined> => {
        const record: ImageCacheRecord | undefined = this.records.get(higherKey);
        if (record === undefined || record.removed) { return undefined; }
        try {
          const data: ArrayBuffer | undefined = await this.storage.read(higherKey);
          if (data === undefined || !await this.validate(data) || epoch !== this.epoch || token.cancelled) { return undefined; }
          record.used = Date.now();
          this.stats.hits++;
          this.storage.touch(higherKey).catch((): void => {});
          return this.hold(higherKey, data);
        } catch (error) { return undefined; }
      });
      if (found !== undefined) { return found; }
    }
    let task: ImageFileTask | undefined = this.pending.get(key);
    if (task?.token.cancelled) { this.pending.delete(key); task = undefined; }
    if (task === undefined) {
      task = new ImageFileTask();
      const own: ImageFileTask = task;
      // Set the task before scheduling: concurrent consumers share one disk read/download.
      this.pending.set(key, own);
      own.promise = this.queue.run<ArrayBuffer | undefined>(
        (): Promise<ArrayBuffer | undefined> => this.readOrDownload(key, url, epoch, force, own.token),
        own.token, undefined, priority);
      own.promise.finally((): void => { if (this.pending.get(key) === own) { this.pending.delete(key); } });
    }
    const shared: ImageFileTask = task;
    if (shared.consumers > 0) { this.stats.shared++; }
    shared.consumers++;
    if (priority === 0) { this.queue.promote(shared.token); }
    let left: boolean = false;
    const leave = (): void => {
      if (left) { return; } left = true; shared.consumers--;
      if (shared.consumers === 0) { shared.token.cancel(); }
    };
    const unsubscribe: () => void = token.onCancel(leave);
    try {
      const data: ArrayBuffer | undefined = await token.race<ArrayBuffer | undefined>(shared.promise, undefined);
      if (epoch !== this.epoch || token.cancelled || data === undefined) { return undefined; }
      return this.hold(key, data);
    } finally { unsubscribe(); leave(); }
  }

  private async readOrDownload(key: string, url: string, epoch: number, force: boolean,
    token: MediaRequestCancellation): Promise<ArrayBuffer | undefined> {
    const record: ImageCacheRecord | undefined = this.records.get(key);
    if (!record?.removed) {
      try {
        const disk: ArrayBuffer | undefined = await this.storage.read(key);
        if (disk !== undefined && disk.byteLength <= ImageCacheLimits.MAX_FILE_BYTES && await this.validate(disk)) {
          if (epoch !== this.epoch || token.cancelled) { return undefined; }
          if (record === undefined) { this.records.set(key, new ImageCacheRecord(key, disk.byteLength, Date.now())); }
          else { record.used = Date.now(); }
          this.stats.hits++;
          this.storage.touch(key).catch((): void => {});
          return disk;
        }
        if (record !== undefined) {
          await this.serial(async (): Promise<void> => { record.removed = true; if (record.holds === 0) { await this.remove(record); } });
        }
      } catch (error) { /* External cache eviction or corrupt data falls through to one network attempt. */ }
    }
    if (epoch !== this.epoch || token.cancelled) { return undefined; }
    if (!force && Date.now() - (this.failed.get(key) ?? 0) < ImageCacheLimits.FAILURE_MS) { return undefined; }
    let data: ArrayBuffer | undefined = undefined;
    this.stats.downloads++;
    try { data = await this.download(url, token); } catch (error) { data = undefined; }
    if (epoch !== this.epoch || token.cancelled) { return undefined; }
    if (data === undefined || data.byteLength === 0 || data.byteLength > ImageCacheLimits.MAX_FILE_BYTES ||
      !await this.validate(data)) {
      if (epoch === this.epoch && !token.cancelled) {
        if (this.failed.size >= 256) { this.failed.clear(); }
        this.failed.set(key, Date.now());
      }
      return undefined;
    }
    if (epoch !== this.epoch || token.cancelled) { return undefined; }
    this.failed.delete(key);
    const valid: ArrayBuffer = data;
    await this.serial(async (): Promise<void> => {
      if (!this.enabled || epoch !== this.epoch || token.cancelled || valid.byteLength > this.limit ||
        this.records.get(key)?.removed) { return; }
      await this.evict(valid.byteLength);
      if (this.usage() + valid.byteLength > this.limit) { return; }
      try {
        await this.storage.write(key, valid);
        if (epoch !== this.epoch || token.cancelled) { await this.storage.remove(key); return; }
        this.records.set(key, new ImageCacheRecord(key, valid.byteLength, Date.now()));
        this.onUsageChange();
      } catch (error) { /* A full disk must not prevent this image from being displayed. */ }
    });
    return epoch === this.epoch && !token.cancelled ? valid : undefined;
  }

  cancelRequests(): void { this.invalidate(); }

  private invalidate(): void {
    this.epoch++; this.failed.clear();
    this.pending.forEach((task: ImageFileTask): void => task.token.cancel());
    this.pending.clear();
  }

  async clear(scope?: string): Promise<ImageCacheClearResult> {
    this.invalidate();
    const prefix: string = scope === undefined ? '' : await this.storage.key(scope, '');
    return this.serial(async (): Promise<ImageCacheClearResult> => {
      await this.initialize(); await this.reconcile();
      const result = new ImageCacheClearResult();
      const records: ImageCacheRecord[] = Array.from(this.records.values());
      for (let index: number = 0; index < records.length; index++) {
        const record: ImageCacheRecord = records[index];
        if (prefix.length > 0 && !record.key.startsWith(prefix)) { continue; }
        record.removed = true;
        if (record.holds > 0) { result.pendingBytes += record.bytes; }
        else if (await this.remove(record)) { result.removedBytes += record.bytes; }
        else { result.failedBytes += record.bytes; }
      }
      this.onUsageChange(); return result;
    });
  }

  private async remove(record: ImageCacheRecord): Promise<boolean> {
    if (this.records.get(record.key) !== record) { return true; }
    try {
      await this.storage.remove(record.key);
      if (this.records.get(record.key) === record) { this.records.delete(record.key); }
      return true;
    } catch (error) { return false; }
  }

  private async evict(reserve: number): Promise<void> {
    const entries: ImageCacheRecord[] = Array.from(this.records.values()).sort(
      (a: ImageCacheRecord, b: ImageCacheRecord): number => a.used - b.used);
    for (let index: number = 0; index < entries.length && this.usage() + reserve > this.limit; index++) {
      if (entries[index].holds === 0) { await this.remove(entries[index]); }
    }
  }
}
