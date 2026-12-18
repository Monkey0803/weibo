/** 多设备布局中的纯尺寸计算，便于页面复用和单元测试。 */
export class AdaptiveLayoutMetrics {
  private static readonly SINGLE_IMAGE_MAX_HEIGHT_RATIO: number = 0.5;
  private static readonly FEED_VIDEO_MAX_HEIGHT_RATIO: number = 0.4;
  private static readonly DETAIL_VIDEO_MAX_HEIGHT_RATIO: number = 0.6;
  private static readonly GRID_ROW_MIN_HEIGHT_RATIO: number = 0.1;
  private static readonly GRID_SINGLE_ROW_MAX_HEIGHT_RATIO: number = 0.5;
  private static readonly GRID_MULTI_ROW_MAX_HEIGHT_RATIO: number = 0.6;
  private static readonly DIALOG_MAX_HEIGHT_RATIO: number = 0.8;

  /** 两个等宽分段都要容纳较长标签，四个按钮不能压缩点击范围。 */
  static needsHomeMenu(available: number, target: number, label: number, padding: number): boolean {
    return available < 4 * target + 2 * Math.max(target, label + 2 * padding);
  }

  /** 三个操作均分宽度。紧凑模式将图标放到计数上方，避免与数字争抢同一行。 */
  static stackPostMetrics(slots: number, scale: number): boolean {
    return scale > 1 || (slots > 0 && slots < 9);
  }

  static singleImageHeight(baseHeightVp: number, windowHeightVp: number): number {
    return AdaptiveLayoutMetrics.capHeight(baseHeightVp, windowHeightVp,
      AdaptiveLayoutMetrics.SINGLE_IMAGE_MAX_HEIGHT_RATIO);
  }

  static videoHeight(baseHeightVp: number, windowHeightVp: number, expanded: boolean): number {
    return AdaptiveLayoutMetrics.capHeight(baseHeightVp, windowHeightVp,
      expanded ? AdaptiveLayoutMetrics.DETAIL_VIDEO_MAX_HEIGHT_RATIO :
        AdaptiveLayoutMetrics.FEED_VIDEO_MAX_HEIGHT_RATIO);
  }

  static gridHeight(baseHeightVp: number, windowHeightVp: number, rowCount: number): number {
    if (windowHeightVp <= 0 || rowCount <= 0) {
      return baseHeightVp;
    }
    const minHeight: number = windowHeightVp * AdaptiveLayoutMetrics.GRID_ROW_MIN_HEIGHT_RATIO * rowCount;
    const maxRatio: number = rowCount === 1 ? AdaptiveLayoutMetrics.GRID_SINGLE_ROW_MAX_HEIGHT_RATIO :
      AdaptiveLayoutMetrics.GRID_MULTI_ROW_MAX_HEIGHT_RATIO;
    return Math.max(minHeight, Math.min(baseHeightVp, windowHeightVp * maxRatio));
  }

  static dialogMaxHeight(windowHeightVp: number): number | undefined {
    return windowHeightVp > 0 ? windowHeightVp * AdaptiveLayoutMetrics.DIALOG_MAX_HEIGHT_RATIO : undefined;
  }

  static attachmentGridHeight(count: number, columns: number, tileHeight: number, gap: number): number {
    if (count <= 0 || columns <= 0) { return 0; }
    const rows: number = Math.ceil(count / columns);
    return rows * tileHeight + Math.max(0, rows - 1) * gap;
  }

  /** 空间不够时由外层 Scroll 承担溢出，输入区不再被附件挤成一条缝。 */
  static editorHeight(viewport: number, attachmentHeight: number, gap: number, minimum: number): number {
    return Math.max(minimum, viewport - attachmentHeight - (attachmentHeight > 0 ? gap : 0));
  }

  private static capHeight(baseHeightVp: number, windowHeightVp: number, maxRatio: number): number {
    if (windowHeightVp <= 0) {
      return baseHeightVp;
    }
    return Math.min(baseHeightVp, windowHeightVp * maxRatio);
  }
}
