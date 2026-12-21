import { fileIo as fs } from '@kit.CoreFileKit';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { util } from '@kit.ArkTS';
import { ImageCacheStorage, ImageCacheRecord } from './ImageFileCache';
import { ImageCacheLimits } from '../common/constants/ImageCacheLimits';

/** 唯一管理 weibo-images-v1；文件名仅为 SHA-256，不记录 URL 或 Cookie。 */
export class ImageDiskStorage implements ImageCacheStorage {
  private directory: string = '';
  private ready: Promise<void> = Promise.resolve();
  private sequence: number = 0;

  initialize(cacheDir: string): void {
    this.directory = cacheDir + '/weibo-images-v1';
    this.ready = this.prepare();
  }

  private async prepare(): Promise<void> {
    try {
      if (!await fs.access(this.directory)) { await fs.mkdir(this.directory); }
      const names: string[] = await fs.listFile(this.directory);
      for (let index: number = 0; index < names.length; index++) {
        if (/^[a-f0-9_]+\.img\.\d+\.part$/.test(names[index])) {
          await fs.unlink(this.directory + '/' + names[index]);
        }
      }
    } catch (error) { /* Disk is optional; live loading remains available. */ }
  }

  private async digest(value: string): Promise<string> {
    if (canIUse('SystemCapability.Security.CryptoFramework.MessageDigest')) {
      try {
        // @SuppressWarnings syscap
        const digest: cryptoFramework.Md = cryptoFramework.createMd('SHA256');
        // @SuppressWarnings syscap
        await digest.update({ data: new util.TextEncoder().encodeInto(value) });
        // @SuppressWarnings syscap
        const result: cryptoFramework.DataBlob = await digest.digest();
        return Array.from(result.data).map((byte: number): string => byte.toString(16).padStart(2, '0')).join('');
      } catch (error) {
        console.error('ImageDiskStorage.digest failed');
        throw error as Error;
      }
    }
    throw new Error('Required system capability unavailable for digest');
  }

  async key(scope: string, url: string): Promise<string> {
    const prefix: string = await this.digest(scope);
    return prefix + '_' + (url.length > 0 ? await this.digest(url) + '.img' : '');
  }

  private path(key: string): string {
    if (this.directory.length === 0 || !/^[a-f0-9]{64}_[a-f0-9]{64}\.img$/.test(key)) { throw new Error('cache-path'); }
    return this.directory + '/' + key;
  }

  async list(): Promise<ImageCacheRecord[]> {
    try {
      await this.ready;
      if (this.directory.length === 0) { return []; }
      const names: string[] = await fs.listFile(this.directory);
      const records: ImageCacheRecord[] = [];
      for (let index: number = 0; index < names.length; index++) {
        const key: string = names[index];
        if (!/^[a-f0-9]{64}_[a-f0-9]{64}\.img$/.test(key)) { continue; }
        try {
          const stat: fs.Stat = await fs.stat(this.path(key));
          records.push(new ImageCacheRecord(key, stat.size, stat.mtime * 1000));
        } catch (error) { /* File may have been removed by the OS. */ }
      }
      return records;
    } catch (error) {
      console.error('ImageDiskStorage.list failed');
      throw error as Error;
    }
  }

  async read(key: string): Promise<ArrayBuffer | undefined> {
    try {
      await this.ready;
      const path: string = this.path(key);
      if (!await fs.access(path)) { return undefined; }
      const stat: fs.Stat = await fs.stat(path);
      if (stat.size <= 0 || stat.size > ImageCacheLimits.MAX_FILE_BYTES) { return new ArrayBuffer(0); }
      const file: fs.File = await fs.open(path, fs.OpenMode.READ_ONLY);
      try {
        const data: ArrayBuffer = new ArrayBuffer(stat.size);
        let offset: number = 0;
        while (offset < data.byteLength) {
          const chunk: ArrayBuffer = new ArrayBuffer(data.byteLength - offset);
          const count: number = await fs.read(file.fd, chunk, { offset: offset, length: chunk.byteLength });
          if (count <= 0) { return new ArrayBuffer(0); }
          new Uint8Array(data).set(new Uint8Array(chunk, 0, count), offset); offset += count;
        }
        return data;
      } finally { await fs.close(file); }
    } catch (error) {
      console.error('ImageDiskStorage.read failed');
      throw error as Error;
    }
  }

  async write(key: string, data: ArrayBuffer): Promise<void> {
    try {
      await this.ready;
      const path: string = this.path(key);
      const temporary: string = path + '.' + (++this.sequence).toString() + '.part';
      try {
        const file: fs.File = await fs.open(temporary, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
        try {
          let offset: number = 0;
          while (offset < data.byteLength) {
            const count: number = await fs.write(file.fd, data.slice(offset));
            if (count <= 0) { throw new Error('cache-write'); } offset += count;
          }
          await fs.fsync(file.fd);
        } finally { await fs.close(file); }
        await fs.rename(temporary, path);
      } finally {
        if (await fs.access(temporary)) { await fs.unlink(temporary); }
      }
    } catch (error) {
      console.error('ImageDiskStorage.write failed');
      throw error as Error;
    }
  }

  async remove(key: string): Promise<void> {
    try {
      const path: string = this.path(key);
      if (await fs.access(path)) { await fs.unlink(path); }
    } catch (error) {
      console.error('ImageDiskStorage.remove failed');
      throw error as Error;
    }
  }

  async touch(key: string): Promise<void> {
    try {
      // utimes uses milliseconds (SDK declaration); persisted mtime is used for restart LRU.
      fs.utimes(this.path(key), Date.now());
    } catch (error) {
      console.error('ImageDiskStorage.touch failed');
      throw error as Error;
    }
  }
}
