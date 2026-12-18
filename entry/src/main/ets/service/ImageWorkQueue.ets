import { MediaRequestCancellation } from './MediaRequestCancellation';
import { ImageCacheLimits } from '../common/constants/ImageCacheLimits';

class ImageWork {
  readonly run: () => Promise<void>;
  readonly cancel: () => void;
  readonly token: MediaRequestCancellation;
  priority: number;
  constructor(run: () => Promise<void>, cancel: () => void, token: MediaRequestCancellation, priority: number) {
    this.run = run; this.cancel = cancel; this.token = token; this.priority = priority;
  }
}

/** 预取最多占用一个槽；可见任务始终排在预取前，取消的排队任务不会执行。 */
export class ImageWorkQueue {
  private active: number = 0;
  private prefetchActive: number = 0;
  private waiting: ImageWork[] = [];

  run<T>(work: () => Promise<T>, token: MediaRequestCancellation, fallback: T, priority: number = 0): Promise<T> {
    return new Promise<T>((resolve): void => {
      let unsubscribe: () => void = (): void => {};
      let started: boolean = false;
      const task = new ImageWork(async (): Promise<void> => {
        started = true;
        try { resolve(token.cancelled ? fallback : await work()); }
        catch (error) { resolve(fallback); }
        finally { unsubscribe(); }
      }, (): void => { resolve(fallback); unsubscribe(); }, token, priority);
      unsubscribe = token.onCancel((): void => {
        this.waiting = this.waiting.filter((item: ImageWork): boolean => item !== task);
        if (!started) { task.cancel(); }
      });
      if (token.cancelled) { task.cancel(); return; }
      // The queue budget limits speculative work, never user-visible demand. A dense
      // virtualized grid can legitimately have more than QUEUED visible images.
      if (this.waiting.length >= ImageCacheLimits.QUEUED) {
        const speculative: number = this.waiting.findIndex((item: ImageWork): boolean => item.priority > 0);
        if (priority > 0) { task.cancel(); return; }
        if (speculative >= 0) { this.waiting.splice(speculative, 1)[0].cancel(); }
      }
      this.waiting.push(task);
      this.waiting.sort((a: ImageWork, b: ImageWork): number => a.priority - b.priority);
      this.drain();
    });
  }

  promote(token: MediaRequestCancellation): void {
    this.waiting.forEach((task: ImageWork): void => { if (task.token === token) { task.priority = 0; } });
    this.waiting.sort((a: ImageWork, b: ImageWork): number => a.priority - b.priority); this.drain();
  }

  private drain(): void {
    while (this.active < ImageCacheLimits.CONCURRENT && this.waiting.length > 0) {
      const next: ImageWork = this.waiting[0];
      if (next.priority > 0 && this.prefetchActive > 0) { return; }
      this.waiting.shift();
      if (next.token.cancelled) { next.cancel(); continue; }
      this.active++;
      if (next.priority > 0) { this.prefetchActive++; }
      next.run().finally((): void => {
        this.active--;
        if (next.priority > 0) { this.prefetchActive--; }
        this.drain();
      });
    }
  }
}

export const imageDownloadQueue: ImageWorkQueue = new ImageWorkQueue();
export const imageDecodeQueue: ImageWorkQueue = new ImageWorkQueue();
