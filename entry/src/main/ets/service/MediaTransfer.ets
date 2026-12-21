import { MediaCacheRegistry, MediaCacheUsage } from './MediaCacheRegistry';
import { imageFileCache } from './ImageResources';
import { MediaRequestCancellation } from './MediaRequestCancellation';
import { ImageFileLease } from './ImageFileCache';
import { MediaUrlPolicy } from './MediaUrlPolicy';
import { SecureMediaResponse, secureMediaTransport } from './SecureMediaTransport';
import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { MediaActionKind, MediaActionPolicy, MediaActionResult, MediaActionStage } from './MediaActionPolicy';
import { http } from '@kit.NetworkKit';
import { WeiboSession } from './WeiboSession';

const MEDIA_DIRECTORY: string = 'weibo-media-actions';

export class MediaTransfer {
  private imageCancellation: MediaRequestCancellation = new MediaRequestCancellation();
  private request: http.HttpRequest | undefined = undefined;
  private finishHop: ((response: SecureMediaResponse) => void) | undefined = undefined;
  private output: fs.File | undefined = undefined;
  private partPath: string = '';
  private finished: boolean = false;
  private cancelled: boolean = false;
  private received: number = 0;
  private total: number = 0;
  private responseCode: number = 0;
  private responseComplete: boolean = false;
  private streamComplete: boolean = false;
  private maxBytes: number = 0;
  private contentType: string = '';
  private quotaReserved: boolean = false;
  private complete: ((result: MediaActionResult) => void) | undefined = undefined;
  private progress: (stage: MediaActionStage, received: number, total: number) => void =
    (_stage: MediaActionStage, _received: number, _total: number): void => {};

  cancel(): void {
    this.cancelled = true;
    this.imageCancellation.cancel();
    this.finish('cancelled');
  }

  async run(context: common.UIAbilityContext, url: string, kind: MediaActionKind,
    progress: (stage: MediaActionStage, received: number, total: number) => void): Promise<MediaActionResult> {
    this.progress = progress;
    this.maxBytes = MediaActionPolicy.maxBytes(kind);
    this.progress(MediaActionStage.CONNECTING, 0, 0);
    const directory: string = context.cacheDir + '/' + MEDIA_DIRECTORY;
    try {
      if (!await fs.access(directory)) {
        await fs.mkdir(directory);
      }
      const usage: MediaCacheUsage = await MediaCacheRegistry.removeOldFiles(directory, this.maxBytes);
      this.quotaReserved = MediaCacheRegistry.reserve(this.maxBytes, usage);
      if (!this.quotaReserved) {
        return new MediaActionResult(false, false, '', '', 'cache-limit');
      }
    } catch (error) {
      return new MediaActionResult(false, false, '', '', 'storage');
    }
    if (this.cancelled) {
      this.releaseQuota();
      return new MediaActionResult(false, true, '', '', 'cancelled');
    }
    const extension: string = MediaActionPolicy.extension(url, kind);
    const fileName: string = 'weibo-' + Date.now().toString() + '.' + extension;
    const finalPath: string = directory + '/' + fileName;
    this.partPath = finalPath + '.part';
    try {
      this.output = fs.openSync(this.partPath, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
      MediaCacheRegistry.activate(this.partPath);
    } catch (error) {
      this.releaseQuota();
      return new MediaActionResult(false, false, '', '', 'storage');
    }
    if (this.cancelled) {
      this.finish('cancelled');
      return new MediaActionResult(false, true, '', '', 'cancelled');
    }
    return new Promise<MediaActionResult>((resolve): void => {
      this.complete = resolve;
      if (kind === MediaActionKind.IMAGE) {
        this.cachedImage(url, finalPath, fileName); return;
      }
      secureMediaTransport.follow(url, (target: string, cookie: string): Promise<SecureMediaResponse> =>
        this.streamHop(target, cookie, kind)).then((response: SecureMediaResponse | undefined): void => {
          if (this.finished) { return; }
          if (response === undefined) { this.finish('network'); return; }
          this.responseCode = response.status;
          this.responseComplete = true;
          this.finishIfReady(finalPath, fileName, kind);
        }).catch((): void => this.finish('network'));
    });
  }

  private async cachedImage(url: string, finalPath: string, fileName: string): Promise<void> {
    const generation: number = WeiboSession.generation();
    let lease: ImageFileLease | undefined = undefined;
    try {
      lease = await imageFileCache.acquire(url, true, this.imageCancellation);
      if (this.cancelled || this.finished || generation !== WeiboSession.generation()) { this.finish('cancelled'); return; }
      if (lease === undefined || this.output === undefined) { this.finish('network'); return; }
      this.progress(MediaActionStage.DOWNLOADING, 0, lease.bytes.byteLength);
      const written: number = await fs.write(this.output.fd, lease.bytes);
      if (this.finished || this.cancelled || generation !== WeiboSession.generation()) { this.finish('cancelled'); return; }
      if (written !== lease.bytes.byteLength) { this.finish('storage'); return; }
      this.received = written; this.total = written; this.responseCode = 200;
      this.responseComplete = true; this.streamComplete = true; this.contentType = 'image/*';
      this.progress(MediaActionStage.DOWNLOADING, written, written);
      this.finishIfReady(finalPath, fileName, MediaActionKind.IMAGE);
    } catch (error) { this.finish('storage'); }
    finally { await lease?.release(); }
  }

  private streamHop(url: string, cookie: string, kind: MediaActionKind): Promise<SecureMediaResponse> {
    try {
      if (this.cancelled || this.finished) { return Promise.resolve<SecureMediaResponse>(new SecureMediaResponse(0)); }
      this.closeOutput();
      this.output = fs.openSync(this.partPath, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
      this.received = 0;
      this.total = 0;
      this.contentType = '';
      this.streamComplete = false;
      return new Promise<SecureMediaResponse>((resolve): void => {
        let status: number = 0;
        let ended: boolean = false;
        let headers: Object = new Object();
        const request: http.HttpRequest = http.createHttp();
        this.request = request;
        this.finishHop = resolve;
        const complete = (): void => {
          if (!ended || status === 0 || this.request !== request) { return; }
          this.finishHop = undefined;
          this.request = undefined;
          request.destroy();
          this.streamComplete = true;
          resolve(new SecureMediaResponse(status, undefined, MediaUrlPolicy.header(headers, 'location')));
        };
        request.on('headersReceive', (received: Object): void => {
          if (this.request !== request) { return; }
          headers = received;
          this.receiveHeaders(received, kind);
        });
        request.on('dataReceive', (chunk: ArrayBuffer): void => {
          if (this.request === request) { this.receiveChunk(chunk); }
        });
        request.on('dataReceiveProgress', (info: http.DataReceiveProgressInfo): void => {
          if (this.request !== request) { return; }
          if (info.totalSize > 0) { this.total = info.totalSize; }
          this.progress(MediaActionStage.DOWNLOADING, this.received, this.total);
        });
        request.on('dataEnd', (): void => { ended = true; complete(); });
        const options: http.HttpRequestOptions = {
          method: http.RequestMethod.GET,
          header: { 'Accept': kind === MediaActionKind.IMAGE ? 'image/*' : 'video/*', 'Cookie': cookie,
            'Referer': WeiboSession.MOBILE_ORIGIN + '/',
            'User-Agent': 'Mozilla/5.0 (Linux; HarmonyOS; Mobile) AppleWebKit/537.36 Mobile Safari/537.36' },
          usingCache: false, maxLimit: this.maxBytes, maxRedirects: 0, connectTimeout: 15000, readTimeout: 120000
        };
        request.requestInStream(url, options).then((code: number): void => {
          status = code; complete();
        }).catch((): void => {
          if (this.request === request) { this.finish('network'); }
          resolve(new SecureMediaResponse(0));
        });
      });
    } catch (error) {
      console.error('MediaTransfer.streamHop failed');
      throw error as Error;
    }
  }

  private receiveHeaders(headers: Object, kind: MediaActionKind): void {
    const serialized: string = JSON.stringify(headers);
    const lengthMatch: RegExpMatchArray | null = serialized.match(/"content-length"\s*:\s*"?(\d+)/i);
    if (lengthMatch !== null) {
      this.total = Number(lengthMatch[1]);
      if (this.total > this.maxBytes) {
        this.finish('size');
        return;
      }
    }
    const typeMatch: RegExpMatchArray | null = serialized.match(/"content-type"\s*:\s*"([^"]+)/i);
    this.contentType = typeMatch === null ? '' : typeMatch[1].toLowerCase();

  }

  private receiveChunk(chunk: ArrayBuffer): void {
    if (this.finished || this.output === undefined) {
      return;
    }
    if (this.received + chunk.byteLength > this.maxBytes) {
      this.finish('size');
      return;
    }
    try {
      if (fs.writeSync(this.output.fd, chunk) !== chunk.byteLength) {
        this.finish('storage');
        return;
      }
      this.received += chunk.byteLength;
      this.progress(MediaActionStage.DOWNLOADING, this.received, this.total);
    } catch (error) {
      this.finish('storage');
    }
  }

  private finishIfReady(finalPath: string, fileName: string, kind: MediaActionKind): void {
    if (this.finished || !this.responseComplete) {
      return;
    }
    if (this.responseCode < 200 || this.responseCode >= 300) {
      this.finish('http-' + this.responseCode.toString());
      return;
    }
    if (!this.streamComplete) {
      return;
    }
    if (!MediaActionPolicy.acceptsContentType(this.contentType, kind)) { this.finish('type'); return; }
    if (this.received <= 0) {
      this.finish('empty');
      return;
    }
    this.closeOutput();
    try {
      fs.renameSync(this.partPath, finalPath);
      MediaCacheRegistry.release(this.partPath);
      this.partPath = '';
      MediaCacheRegistry.activate(finalPath);
      this.finished = true;
      this.releaseQuota();
      this.request?.destroy();
      this.request = undefined;
      this.complete?.(new MediaActionResult(true, false, finalPath, fileName));
      this.complete = undefined;
    } catch (error) {
      this.finish(kind === MediaActionKind.IMAGE ? 'image-file' : 'video-file');
    }
  }

  private finish(message: string): void {
    if (this.finished) {
      return;
    }
    this.finished = true;
    this.finishHop?.(new SecureMediaResponse(0));
    this.finishHop = undefined;
    this.releaseQuota();
    this.closeOutput();
    try {
      this.request?.destroy();
    } catch (error) {
    }
    this.request = undefined;
    if (this.partPath.length > 0) {
      MediaCacheRegistry.release(this.partPath);
      try {
        fs.unlinkSync(this.partPath);
      } catch (error) {
      }
      this.partPath = '';
    }
    this.complete?.(new MediaActionResult(false, this.cancelled, '', '', message));
    this.complete = undefined;
  }

  private closeOutput(): void {
    if (this.output !== undefined) {
      try {
        fs.closeSync(this.output);
      } catch (error) {
      }
      this.output = undefined;
    }
  }

  private releaseQuota(): void {
    if (!this.quotaReserved) {
      return;
    }
    this.quotaReserved = false;
    MediaCacheRegistry.releaseReservation(this.maxBytes);
  }
}
