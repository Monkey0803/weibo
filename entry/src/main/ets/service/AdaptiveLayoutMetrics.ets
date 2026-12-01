/** 多设备布局中的纯尺寸计算，便于页面复用和单元测试。 */
export class AdaptiveLayoutMetrics {
  private static readonly SINGLE_IMAGE_MAX_HEIGHT_RATIO: number = 0.5;
  private static readonly FEED_VIDEO_MAX_HEIGHT_RATIO: number = 0.4;
  private static readonly DETAIL_VIDEO_MAX_HEIGHT_RATIO: number = 0.6;
  private static readonly GRID_ROW_MIN_HEIGHT_RATIO: number = 0.1;
  private static readonly GRID_SINGLE_ROW_MAX_HEIGHT_RATIO: number = 0.5;
  private static readonly GRID_MULTI_ROW_MAX_HEIGHT_RATIO: number = 0.6;
  private static readonly DIALOG_MAX_HEIGHT_RATIO: number = 0.8;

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

  private static capHeight(baseHeightVp: number, windowHeightVp: number, maxRatio: number): number {
    if (windowHeightVp <= 0) {
      return baseHeightVp;
    }
    return Math.min(baseHeightVp, windowHeightVp * maxRatio);
  }
}
