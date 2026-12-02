import { BusinessError } from '@kit.BasicServicesKit';
import { NoticeRequest } from '../NotificationService';

export interface NoticePresentationPort {
  open(request: NoticeRequest, generation: number): Promise<number>;
  close(dialogId: number): void;
  fallback(request: NoticeRequest): void;
}

/** ArkTS 原生适配端口；闭包在调用时访问外壳 UIContext。 */
export class NoticeCallbacks implements NoticePresentationPort {
  private readonly openDialog: (request: NoticeRequest, generation: number) => Promise<number>;
  private readonly closeDialog: (dialogId: number) => void;
  private readonly showFallback: (request: NoticeRequest) => void;
  constructor(open: (request: NoticeRequest, generation: number) => Promise<number>,
    close: (dialogId: number) => void, fallback: (request: NoticeRequest) => void) {
    this.openDialog = open; this.closeDialog = close; this.showFallback = fallback;
  }
  open(request: NoticeRequest, generation: number): Promise<number> { return this.openDialog(request, generation); }
  close(dialogId: number): void { this.closeDialog(dialogId); }
  fallback(request: NoticeRequest): void { this.showFallback(request); }
}

export interface NoticeScheduler {
  schedule(action: () => void, durationMs: number): number;
  cancel(timer: number): void;
}

class NativeNoticeScheduler implements NoticeScheduler {
  schedule(action: () => void, durationMs: number): number { return setTimeout(action, durationMs); }
  cancel(timer: number): void { clearTimeout(timer); }
}

/** 外壳单实例所有；不持有页面/窗口，释放时使迟到 open 和回调失效。 */
export class NoticePresentation {
  private generation: number = 0;
  private dialogId: number | undefined = undefined;
  private timer: number | undefined = undefined;
  private handled: boolean = false;
  private request: NoticeRequest | undefined = undefined;
  private readonly port: NoticePresentationPort;
  private readonly scheduler: NoticeScheduler;

  constructor(port: NoticePresentationPort, scheduler: NoticeScheduler = new NativeNoticeScheduler()) {
    this.port = port;
    this.scheduler = scheduler;
  }

  accepts(generation: number): boolean { return generation === this.generation; }

  dismiss(): void {
    this.generation += 1;
    this.clearTimer();
    const dialogId: number | undefined = this.dialogId;
    this.dialogId = undefined;
    if (dialogId !== undefined) {
      try { this.port.close(dialogId); }
      catch (err) {
        const error: BusinessError = err as BusinessError;
        console.error('closeCustomDialog (notice) failed: ' + error.code.toString());
      }
    }
  }

  async present(request: NoticeRequest): Promise<void> {
    this.dismiss();
    const generation: number = this.generation;
    this.handled = false;
    this.request = request;
    try {
      const dialogId: number = await this.port.open(request, generation);
      if (!this.accepts(generation)) { this.port.close(dialogId); return; }
      this.dialogId = dialogId;
      this.timer = this.scheduler.schedule((): void => {
        if (this.accepts(generation)) { this.dismiss(); }
      }, request.durationMs);
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      console.error('openCustomDialog (notice) failed: ' + error.code.toString());
      if (this.accepts(generation)) { this.port.fallback(request); }
    }
  }

  disappeared(generation: number): void {
    if (this.accepts(generation)) { this.dialogId = undefined; this.clearTimer(); }
  }

  performAction(generation: number): void {
    if (this.handled || !this.accepts(generation)) { return; }
    this.handled = true;
    const action: (() => void) | undefined = this.request?.onAction;
    this.dismiss();
    if (action !== undefined) { action(); }
  }

  private clearTimer(): void {
    if (this.timer !== undefined) { this.scheduler.cancel(this.timer); this.timer = undefined; }
  }
}
