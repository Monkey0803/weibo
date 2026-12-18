export class RateLimitPolicy {
  private until: number = 0;

  observe(status: number, message: string, header: string, now: number): number {
    if (!RateLimitPolicy.isLimited(status, message)) { return 0; }
    const wait: number = RateLimitPolicy.retryAfterMs(header, now);
    this.until = Math.max(this.until, now + wait);
    return this.remaining(now);
  }

  remaining(now: number): number { return Math.max(0, this.until - now); }

  static readonly DEFAULT_WAIT_MS: number = 60000;
  static readonly MAX_WAIT_MS: number = 24 * 60 * 60 * 1000;

  static isLimited(status: number, message: string, errorCode: number = 0): boolean {
    return status === 429 || [10022, 10023, 10024].includes(errorCode) ||
      /操作.{0,4}频繁|访问.{0,4}频繁|请求.{0,4}频繁|请求次数过多|频率限制|rate.?limit|too many requests/i.test(message);
  }

  static retryAfterMs(value: string, now: number): number {
    const raw: string = value.trim();
    let wait: number = RateLimitPolicy.DEFAULT_WAIT_MS;
    if (/^\d+$/.test(raw)) { wait = Number(raw) * 1000; }
    else if (raw.length > 0) {
      const date: number = Date.parse(raw);
      if (Number.isFinite(date)) { wait = Math.max(0, date - now); }
    }
    return Math.min(RateLimitPolicy.MAX_WAIT_MS, Math.max(1000, wait));
  }
}
