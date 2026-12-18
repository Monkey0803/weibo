import { fileIo as fs } from '@kit.CoreFileKit';

const STALE_MEDIA_AGE_SECONDS: number = 24 * 60 * 60;
const MAX_CACHE_BYTES: number = 1024 * 1024 * 1024;
const MAX_CACHE_FILES: number = 8;

class MediaCacheEntry {
  readonly path: string;
  readonly size: number;
  readonly mtime: number;

  constructor(path: string, size: number, mtime: number) {
    this.path = path;
    this.size = size;
    this.mtime = mtime;
  }
}

export class MediaCacheUsage {
  readonly bytes: number;
  readonly files: number;

  constructor(bytes: number, files: number) {
    this.bytes = bytes;
    this.files = files;
  }
}

export class MediaCacheRegistry {
  private static activePaths: Set<string> = new Set<string>();
  private static reservedBytes: number = 0;
  private static reservedFiles: number = 0;

  static batchSize(): number { return MAX_CACHE_FILES; }

  static activate(path: string): void {
    MediaCacheRegistry.activePaths.add(path);
  }

  static release(path: string): void {
    MediaCacheRegistry.activePaths.delete(path);
  }

  static isActive(path: string): boolean {
    return MediaCacheRegistry.activePaths.has(path);
  }

  static reserve(bytes: number, observed: MediaCacheUsage): boolean {
    if (observed.bytes + MediaCacheRegistry.reservedBytes + bytes > MAX_CACHE_BYTES ||
      observed.files + MediaCacheRegistry.reservedFiles + 1 > MAX_CACHE_FILES) {
      return false;
    }
    MediaCacheRegistry.reservedBytes += bytes;
    MediaCacheRegistry.reservedFiles += 1;
    return true;
  }

  static releaseReservation(bytes: number): void {
    MediaCacheRegistry.reservedBytes = Math.max(0, MediaCacheRegistry.reservedBytes - bytes);
    MediaCacheRegistry.reservedFiles = Math.max(0, MediaCacheRegistry.reservedFiles - 1);
  }

  static currentReservedBytes(): number {
    return MediaCacheRegistry.reservedBytes;
  }

  static currentReservedFiles(): number {
    return MediaCacheRegistry.reservedFiles;
  }
  static async removeOldFiles(directory: string, reservedBytes: number): Promise<MediaCacheUsage> {
    let names: string[] = [];
    try {
      names = await fs.listFile(directory);
    } catch (error) {
      return new MediaCacheUsage(0, 0);
    }
    const entries: MediaCacheEntry[] = [];
    let totalBytes: number = 0;
    const nowSeconds: number = Date.now() / 1000;
    for (let index: number = 0; index < names.length; index += 1) {
      if (names[index].startsWith('weibo-')) {
        const path: string = directory + '/' + names[index];
        try {
          const stat: fs.Stat = await fs.stat(path);
          const ageSeconds: number = nowSeconds - stat.mtime;
          if (ageSeconds >= STALE_MEDIA_AGE_SECONDS && !MediaCacheRegistry.isActive(path)) {
            await fs.unlink(path);
          } else {
            entries.push(new MediaCacheEntry(path, stat.size, stat.mtime));
            totalBytes += stat.size;
          }
        } catch (error) {
        }
      }
    }
    entries.sort((left: MediaCacheEntry, right: MediaCacheEntry): number => left.mtime - right.mtime);
    while (entries.length + MediaCacheRegistry.currentReservedFiles() >= MAX_CACHE_FILES ||
      totalBytes + MediaCacheRegistry.currentReservedBytes() + reservedBytes > MAX_CACHE_BYTES) {
      let removableIndex: number = -1;
      for (let index: number = 0; index < entries.length; index += 1) {
        if (!MediaCacheRegistry.isActive(entries[index].path)) {
          removableIndex = index;
          break;
        }
      }
      if (removableIndex < 0) {
        break;
      }
      const removable: MediaCacheEntry = entries[removableIndex];
      let removed: boolean = false;
      try {
        await fs.unlink(removable.path);
        totalBytes -= removable.size;
        removed = true;
      } catch (error) {
      }
      if (!removed) {
        break;
      }
      entries.splice(removableIndex, 1);
    }
    return new MediaCacheUsage(totalBytes, entries.length);
  }
}
