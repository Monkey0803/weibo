/*
 * CommonConstants.ets — 应用级通用逻辑常量。
 *
 * 纯逻辑常量（超时、分页、默认下标等）集中在这里；随环境变化的颜色 / 文本 / 尺寸
 * 一律走 resources（color.json / string.json / float.json）。
 */
export class CommonConstants {
  static readonly COMMENT_REPLY_PREVIEW_COUNT: number = 2;
  static readonly COMMENT_REPLY_PREVIEW_LINES: number = 2;
  /** 应用启动时的默认页签下标。 */
  static readonly DEFAULT_TAB_INDEX: number = 0;

  /** 图片预览双指缩放上限。 */
  static readonly IMAGE_PREVIEW_MAX_SCALE: number = 4;
  static readonly IMAGE_PREVIEW_DOUBLE_TAP_SCALE: number = 2.5;

  /** 附件切图：越过图片边缘后的距离比例与水平意图比。 */
  static readonly ATTACHMENT_SWIPE_WIDTH_RATIO: number = 0.15;
  static readonly ATTACHMENT_SWIPE_AXIS_RATIO: number = 1.5;

  /** 信息流距末尾剩余条目数达到该阈值时预加载下一页。 */
  static readonly AUTO_LOAD_MORE_THRESHOLD: number = 3;
  /** 复杂微博卡片在可见区域外保留的预加载数量。 */
  static readonly POST_LIST_CACHED_COUNT: number = 4;
  /** 轻量评论或用户行在可见区域外保留的预加载数量。 */
  static readonly LIGHT_LIST_CACHED_COUNT: number = 8;
  /** 轻量列表距末尾达到该数量时预取下一页。 */
  static readonly LIGHT_LIST_PREFETCH_DISTANCE: number = 6;

  /** 信息流滚动超过约一屏后显示返回顶部按钮（vp）。 */
  static readonly BACK_TO_TOP_SHOW_OFFSET_VP: number = 600;

  /** 自由窗口连续缩放时合并窗口尺寸事件，避免高频重绘信息流。 */
  static readonly WINDOW_SIZE_DEBOUNCE_MS: number = 150;

  /** 旋转无需改变尺寸或窗口被永久调整时，导航恢复等待的有界回退。 */
  static readonly FULLSCREEN_LAYOUT_RESTORE_TIMEOUT_MS: number = 2000;

  /** HDS 紧凑标题栏（MINI）高度（vp），用于内容顶部占位与动态隐藏距离。 */
  static readonly TITLE_BAR_HEIGHT_VP: number = 56;

  /** 短页留出约四分之一屏滚动范围，避免刚收起标题栏就触底并被 HDS 自动显示。 */
  static shortContentScrollDistance(viewportHeight: number): number {
    return Math.max(CommonConstants.TITLE_BAR_SCROLL_DISTANCE_VP, viewportHeight / 4);
  }

  /** 内容不足一屏时，补足实际可滚动距离。 */
  static shortContentEndOffset(viewportHeight: number, contentHeight: number): number {
    return Math.max(0, viewportHeight + CommonConstants.shortContentScrollDistance(viewportHeight) - contentHeight);
  }

  /**
   * 标题栏 / 状态栏的动态显隐（沉浸光感的一环）。
   * - true  —— 上滑到固定位置隐藏、下滑到固定位置显示（HideMode.SCROLL_UP_TO）。
   *            需配合 bindToScrollable。
   * - false —— 标题栏 / 状态栏常驻。
   * 与内容是否穿透标题栏无关。
   */
  static readonly TITLE_BAR_DYNAMIC_HIDE: boolean = true;

  /** 动态显隐的滚动偏移阈值（vp）：滚动到该位置开始隐藏标题栏。 */
  static readonly TITLE_BAR_HIDE_OFFSET_VP: number = 0;

  /** 标题栏隐藏长度与滚动距离之比，取值 [1.0, 3.0]（每滚动 1vp，标题栏隐藏 1/hideRatio vp）。 */
  static readonly TITLE_BAR_HIDE_RATIO: number = 2.0;

  /** 标题栏按 hideRatio 完整收起所需的最短滚动距离。 */
  static readonly TITLE_BAR_SCROLL_DISTANCE_VP: number =
    CommonConstants.TITLE_BAR_HEIGHT_VP * CommonConstants.TITLE_BAR_HIDE_RATIO;

  /** 动态模糊的生效区间（vp）：滚动偏移在 [start, end] 之间时标题栏逐渐变模糊。 */
  static readonly TITLE_BAR_BLUR_START_VP: number = 0;
  static readonly TITLE_BAR_BLUR_END_VP: number = 20;
}
