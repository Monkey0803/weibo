/*
 * DeviceService.ets — 主窗口尺寸与代码侧断点（@ObservedV2）。
 *
 * `ResponsiveContent` 继续使用 GridRow 声明式断点；需要在代码中切换结构或按窗口高度
 * 约束媒体时，统一读取这里的 vp 尺寸。订阅由 EntryAbility 持有，旋转、折叠、分屏和
 * 悬浮窗缩放都走同一条 windowSizeChange 更新链路。
 */

import { window } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BreakpointConstants } from '../common/constants/BreakpointConstants';
import { CommonConstants } from '../common/constants/CommonConstants';

const DOMAIN: number = 0x0000;
const TAG: string = 'DeviceService';

interface DeviceViewportSnapshot {
  widthVp: number;
  heightVp: number;
}

interface DeviceNavigationLayoutWaiter {
  promise: Promise<void>;
  complete: () => void;
  timer: number | undefined;
}

@ObservedV2
export class DeviceService {
  @Trace windowWidthVp: number = 0;
  @Trace windowHeightVp: number = 0;
  /** 窗口是否达到「宽屏」断点（>= 840vp：平板 / 横屏 / 折叠展开）。 */
  @Trace wide: boolean = false;
  /** 导航宿主的断点：全屏期间冻结，实际窗口尺寸仍继续更新。 */
  @Trace navigationWide: boolean = false;
  private nextLayoutOwner: number = 0;
  private layoutOwners: Set<number> = new Set<number>();
  private layoutWaiters: Map<number, DeviceNavigationLayoutWaiter> =
    new Map<number, DeviceNavigationLayoutWaiter>();
  private mainWindow: window.Window | undefined = undefined;
  private resizeTimer: number | undefined = undefined;
  private pendingViewport: DeviceViewportSnapshot | undefined = undefined;

  /** 只应由 EntryAbility 对主窗口调用。 */
  attach(mainWindow: window.Window): void {
    this.detach();
    this.mainWindow = mainWindow;
    try {
      const rect: window.Rect = mainWindow.getWindowProperties().windowRect;
      this.applyWindowSize({ width: rect.width, height: rect.height });
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.error(DOMAIN, TAG, 'read initial window size failed: %{public}d', error.code);
    }
    try {
      mainWindow.on('windowSizeChange', onWindowSizeChange);
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.error(DOMAIN, TAG, 'windowSizeChange listen failed: %{public}d', error.code);
    }
  }

  /** 与 attach 成对，只应由 EntryAbility 调用。 */
  detach(): void {
    this.layoutOwners.clear();
    this.navigationWide = this.wide;
    for (const owner of this.layoutWaiters.keys()) {
      this.completeLayoutWaiter(owner);
    }
    this.pendingViewport = undefined;
    if (this.resizeTimer !== undefined) {
      clearTimeout(this.resizeTimer);
      this.resizeTimer = undefined;
    }
    const mainWindow: window.Window | undefined = this.mainWindow;
    if (mainWindow !== undefined) {
      try {
        mainWindow.off('windowSizeChange', onWindowSizeChange);
      } catch (err) {
        const error: BusinessError = err as BusinessError;
        hilog.error(DOMAIN, TAG, 'windowSizeChange off failed: %{public}d', error.code);
      }
    }
    this.mainWindow = undefined;
  }

  /** 在切换方向前获取，防止底层导航换树销毁全屏播放器。 */
  acquireNavigationLayout(): number {
    const owner: number = ++this.nextLayoutOwner;
    this.layoutOwners.add(owner);
    return owner;
  }

  /** 方向请求的 Promise 只代表请求完成；等实际窗口回到原导航断点后再交还宿主。 */
  waitForNavigationLayout(owner: number): Promise<void> {
    if (!this.layoutOwners.has(owner)) {
      return Promise.resolve();
    }
    this.flushPendingViewport();
    this.refreshViewport();
    if (this.wide === this.navigationWide) {
      return Promise.resolve();
    }
    const existing: DeviceNavigationLayoutWaiter | undefined = this.layoutWaiters.get(owner);
    if (existing !== undefined) {
      return existing.promise;
    }
    let complete: () => void = (): void => {};
    const promise: Promise<void> = new Promise<void>((resolve: () => void): void => {
      complete = resolve;
    });
    const waiter: DeviceNavigationLayoutWaiter = { promise: promise, complete: complete, timer: undefined };
    this.layoutWaiters.set(owner, waiter);
    waiter.timer = setTimeout((): void => {
      hilog.warn(DOMAIN, TAG, 'fullscreen layout restore timed out; adopting current viewport');
      this.refreshViewport();
      this.completeLayoutWaiter(owner);
    }, CommonConstants.FULLSCREEN_LAYOUT_RESTORE_TIMEOUT_MS);
    return promise;
  }

  /** 最后一个持有者释放时采用最新断点；旧窗口和重复回调不能解除新锁。 */
  releaseNavigationLayout(owner: number): void {
    if (!this.layoutOwners.has(owner)) {
      return;
    }
    if (this.layoutOwners.size === 1) {
      // 方向恢复完成时，竖屏事件可能还在防抖队列，不能先切到旧的横屏宿主。
      this.flushPendingViewport();
      this.refreshViewport();
    }
    this.layoutOwners.delete(owner);
    this.completeLayoutWaiter(owner);
    if (this.layoutOwners.size === 0) {
      this.navigationWide = this.wide;
    }
  }

  private completeLayoutWaiter(owner: number): void {
    const waiter: DeviceNavigationLayoutWaiter | undefined = this.layoutWaiters.get(owner);
    if (waiter === undefined) {
      return;
    }
    this.layoutWaiters.delete(owner);
    if (waiter.timer !== undefined) {
      clearTimeout(waiter.timer);
    }
    waiter.complete();
  }

  /** 窗口适配边界的 VP 输入，独立于导航布局锁，供尺寸事件与回归测试共用。 */
  updateViewport(widthVp: number, heightVp: number): void {
    this.windowWidthVp = widthVp;
    this.windowHeightVp = heightVp;
    this.wide = widthVp >= BreakpointConstants.WIDE_MIN_WIDTH_VP;
    if (this.layoutOwners.size === 0) {
      this.navigationWide = this.wide;
    }
    if (this.wide === this.navigationWide) {
      for (const owner of this.layoutWaiters.keys()) {
        this.completeLayoutWaiter(owner);
      }
    }
  }

  /** 连续拖拽自由窗口时合并高频事件。 */
  scheduleWindowSize(size: window.Size): void {
    const mainWindow: window.Window | undefined = this.mainWindow;
    if (mainWindow === undefined) {
      return;
    }
    try {
      this.scheduleViewport(mainWindow.getUIContext().px2vp(size.width),
        mainWindow.getUIContext().px2vp(size.height));
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.error(DOMAIN, TAG, 'schedule window size failed: %{public}d', error.code);
    }
  }

  /** 尺寸事件的 VP 防抖入口；最后一次解锁也会同步处理该快照。 */
  scheduleViewport(widthVp: number, heightVp: number): void {
    if (this.resizeTimer !== undefined) {
      clearTimeout(this.resizeTimer);
    }
    this.pendingViewport = { widthVp: widthVp, heightVp: heightVp };
    this.resizeTimer = setTimeout(() => {
      this.resizeTimer = undefined;
      this.flushPendingViewport();
    }, CommonConstants.WINDOW_SIZE_DEBOUNCE_MS);
  }

  private flushPendingViewport(): void {
    if (this.resizeTimer !== undefined) {
      clearTimeout(this.resizeTimer);
      this.resizeTimer = undefined;
    }
    const pending: DeviceViewportSnapshot | undefined = this.pendingViewport;
    this.pendingViewport = undefined;
    if (pending !== undefined) {
      this.updateViewport(pending.widthVp, pending.heightVp);
    }
  }

  private refreshViewport(): void {
    const mainWindow: window.Window | undefined = this.mainWindow;
    if (mainWindow === undefined) {
      return;
    }
    try {
      const rect: window.Rect = mainWindow.getWindowProperties().windowRect;
      this.applyWindowSize({ width: rect.width, height: rect.height });
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.error(DOMAIN, TAG, 'refresh window size failed: %{public}d', error.code);
    }
  }

  private applyWindowSize(size: window.Size): void {
    const mainWindow: window.Window | undefined = this.mainWindow;
    if (mainWindow === undefined) {
      return;
    }
    try {
      const widthVp: number = mainWindow.getUIContext().px2vp(size.width);
      const heightVp: number = mainWindow.getUIContext().px2vp(size.height);
      this.updateViewport(widthVp, heightVp);
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.error(DOMAIN, TAG, 'convert window size failed: %{public}d', error.code);
    }
  }
}

export const deviceService: DeviceService = new DeviceService();

function onWindowSizeChange(size: window.Size): void {
  deviceService.scheduleWindowSize(size);
}
