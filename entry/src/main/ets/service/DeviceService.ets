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

@ObservedV2
export class DeviceService {
  @Trace windowWidthVp: number = 0;
  @Trace windowHeightVp: number = 0;
  /** 窗口是否达到「宽屏」断点（>= 840vp：平板 / 横屏 / 折叠展开）。 */
  @Trace wide: boolean = false;
  private mainWindow: window.Window | undefined = undefined;
  private resizeTimer: number | undefined = undefined;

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

  /** 连续拖拽自由窗口时合并高频事件。 */
  scheduleWindowSize(size: window.Size): void {
    if (this.resizeTimer !== undefined) {
      clearTimeout(this.resizeTimer);
    }
    const pendingSize: window.Size = { width: size.width, height: size.height };
    this.resizeTimer = setTimeout(() => {
      this.resizeTimer = undefined;
      this.applyWindowSize(pendingSize);
    }, CommonConstants.WINDOW_SIZE_DEBOUNCE_MS);
  }

  private applyWindowSize(size: window.Size): void {
    const mainWindow: window.Window | undefined = this.mainWindow;
    if (mainWindow === undefined) {
      return;
    }
    try {
      const widthVp: number = mainWindow.getUIContext().px2vp(size.width);
      const heightVp: number = mainWindow.getUIContext().px2vp(size.height);
      const nextWide: boolean = widthVp >= BreakpointConstants.WIDE_MIN_WIDTH_VP;
      if (this.windowWidthVp !== widthVp) {
        this.windowWidthVp = widthVp;
      }
      if (this.windowHeightVp !== heightVp) {
        this.windowHeightVp = heightVp;
      }
      if (this.wide !== nextWide) {
        this.wide = nextWide;
      }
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
