import { EmotionEditorLimits } from '../common/constants/EmotionEditorLimits';

/** Per-editor bounded failure state; saturation backs off without erasing other URLs' cooldowns. */
export class EmotionEditorImagePolicy {
  private failures: Map<string, number> = new Map<string, number>();
  private blockedUntil: number = 0;

  beginPass(now: number): boolean {
    if (now < this.blockedUntil) { return false; }
    this.failures.forEach((until: number, url: string): void => { if (until <= now) { this.failures.delete(url); } });
    return true;
  }
  allowed(url: string, now: number): boolean { return now >= this.blockedUntil && now >= (this.failures.get(url) ?? 0); }
  failed(url: string, now: number): void {
    if (this.failures.has(url) || this.failures.size < EmotionEditorLimits.RETAINED_IMAGES) {
      this.failures.set(url, now + EmotionEditorLimits.IMAGE_RETRY_MS);
    } else { this.blockedUntil = now + EmotionEditorLimits.IMAGE_RETRY_MS; }
  }
  succeeded(url: string): void { this.failures.delete(url); }
  clear(): void { this.failures.clear(); this.blockedUntil = 0; }
}
