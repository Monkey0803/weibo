/*
 * BreakpointConstants.ets — 响应式断点配置。
 *
 * 用 ArkUI 的 GridRow/GridCol 断点（以**窗口**宽度为参照）做多设备适配：
 * 自定义两个断点对应三档：xs < 600vp、sm 600–840vp（不含 840）、md >= 840vp。
 * 内容在 sm/md 下分别使用 10/8 列并居中，避免大屏上一行文字拉满整个宽度。
 */
export class BreakpointConstants {
  /** 栅格总列数。 */
  static readonly GRID_COLUMNS: number = 12;
  /** 窗口宽度断点（vp）：xs -> sm -> md。 */
  static readonly WINDOW_BREAKPOINTS: string[] = ['600vp', '840vp'];
  /** 个人资料卡核心操作由两行收敛为单行的组件宽度断点。 */
  static readonly PROFILE_HEADER_BREAKPOINTS: string[] = ['360vp'];
  /** 「宽屏」代码侧断点（自定义 md 起点）。 */
  static readonly WIDE_MIN_WIDTH_VP: number = 840;
}
