/** 每个媒体消费者独立拥有取消信号，清理不影响其他请求。 */
export class MediaRequestCancellation {
  cancelled: boolean = false;
  private listeners: Set<() => void> = new Set<() => void>();

  cancel(): void {
    if (this.cancelled) { return; }
    this.cancelled = true;
    const listeners: (() => void)[] = Array.from(this.listeners);
    this.listeners.clear();
    listeners.forEach((listener: () => void): void => {
      try { listener(); } catch (error) { /* One platform abort failure must not block other cleanup. */ }
    });
  }

  onCancel(listener: () => void): () => void {
    if (this.cancelled) { listener(); return (): void => {}; }
    this.listeners.add(listener);
    return (): void => { this.listeners.delete(listener); };
  }

  async race<T>(work: Promise<T>, cancelledValue: T): Promise<T> {
    let unsubscribe: () => void = (): void => {};
    const cancelled: Promise<T> = new Promise<T>((resolve): void => {
      unsubscribe = this.onCancel((): void => resolve(cancelledValue));
    });
    try { return await Promise.race<T>([work, cancelled]); }
    finally { unsubscribe(); }
  }
}
