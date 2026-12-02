/** 仅供原生测试入口：内容加载与窗口真实显示都完成后，原子领取一次执行权。 */
export class NativeTestRunGate {
  started: boolean = false;
  private loaded: boolean = false;
  private visible: boolean = false;
  private closed: boolean = false;

  contentReady(): boolean { this.loaded = true; return this.claim(); }
  shown(): boolean { this.visible = true; return this.claim(); }
  hidden(): void { this.visible = false; }
  close(): boolean {
    if (this.closed) { return false; }
    this.closed = true;
    return true;
  }
  diagnostic(): string {
    return 'contentReady=' + this.loaded.toString() + ' shown=' + this.visible.toString() +
      ' started=' + this.started.toString() + ' closed=' + this.closed.toString();
  }
  private claim(): boolean {
    if (this.closed || this.started || !this.loaded || !this.visible) { return false; }
    this.started = true;
    return true;
  }
}

export interface NativeTestScreenOn {
  setWindowKeepScreenOn(keep: boolean): Promise<void>;
}

/** 每个 WindowStage 的独立保活租约；过期异步初始化不能重新持有窗口。 */
export class NativeTestWindowLease {
  private closed: boolean = false;
  private preparing: boolean = false;
  private owned: NativeTestScreenOn | undefined = undefined;

  async prepare(windowFactory: () => NativeTestScreenOn): Promise<boolean> {
    if (this.closed || this.preparing) { return false; }
    this.preparing = true;
    let captured: NativeTestScreenOn | undefined = undefined;
    try {
      captured = windowFactory();
      this.owned = captured;
      await captured.setWindowKeepScreenOn(true);
      if (this.closed) { await this.disable(captured); return false; }
      return true;
    } catch (_err) {
      if (captured !== undefined) { await this.disable(captured); }
      return false;
    }
  }

  release(): void {
    this.closed = true;
    const captured: NativeTestScreenOn | undefined = this.owned;
    this.owned = undefined;
    if (captured !== undefined) { this.disable(captured); }
  }

  private async disable(captured: NativeTestScreenOn): Promise<void> {
    try { await captured.setWindowKeepScreenOn(false); } catch (_err) {}
  }
}
