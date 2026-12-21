import { UIContext } from '@kit.ArkUI';

/** 固定壳层的文字槽位与内容占位共用同一预算，由 Ability 配置生命周期更新。 */
@ObservedV2
export class AppTypographyMetrics {
  @Trace fontScale: number = 1;

  /** 输入可见文字行 + 上下内边距；不能只沿用未缩放的控件最小高度。 */
  textInputHeight(lineHeight: number, verticalPadding: number, minimum: number, lines: number = 1): number {
    return Math.max(minimum, lineHeight * this.fontScale * lines + verticalPadding * 2);
  }

  inputMinHeight(uiContext: UIContext, padding: Resource, lines: number = 1): Length {
    try {
      const context = uiContext.getHostContext();
      if (context === undefined) { return $r('app.float.input_min_height'); }
      const line: number = uiContext.px2vp(context.resourceManager.getNumber($r('app.float.type_body_line_height').id));
      const inset: number = uiContext.px2vp(context.resourceManager.getNumber(padding.id));
      const minimum: number = uiContext.px2vp(context.resourceManager.getNumber($r('app.float.input_min_height').id));
      return this.textInputHeight(line, inset, minimum, lines);
    } catch (error) {
      console.warn('AppTypographyMetrics.inputMinHeight failed');
      return $r('app.float.input_min_height');
    }
  }

  dialogMessageMaxHeight(uiContext: UIContext, totalHeight: number | undefined): Length | undefined {
    try {
      if (totalHeight === undefined || !Number.isFinite(totalHeight)) {
        return undefined;
      }
      const context = uiContext.getHostContext();
      if (context === undefined) {
        return totalHeight / 2;
      }
      const titleLine: number = uiContext.px2vp(context.resourceManager.getNumber($r('app.float.type_section_line_height').id));
      const bodyLine: number = uiContext.px2vp(context.resourceManager.getNumber($r('app.float.type_body_line_height').id));
      const outerPadding: number = uiContext.px2vp(context.resourceManager.getNumber($r('app.float.space_20').id));
      const groupGap: number = uiContext.px2vp(context.resourceManager.getNumber($r('app.float.space_16').id));
      const buttonPadding: number = uiContext.px2vp(context.resourceManager.getNumber($r('app.float.space_8').id));
      const reserved: number = (titleLine + bodyLine) * this.fontScale * 2 +
        outerPadding * 2 + groupGap * 2 + buttonPadding * 2;
      return Math.max(bodyLine * this.fontScale, totalHeight - reserved);
    } catch (error) {
      console.warn('AppTypographyMetrics.dialogMessageMaxHeight failed');
      return undefined;
    }
  }

  /** 纯布局预算：资源读取与字号计算分离，便于测试不同字体配置。 */
  statisticsHeight(titleLine: number, metadataLine: number, gap: number, minimum: number): number {
    return Math.max(minimum, (titleLine + metadataLine) * this.fontScale + gap);
  }

  profileStatsHeight(uiContext: UIContext): Length {
    try {
      const context = uiContext.getHostContext();
      if (context === undefined) {
        return $r('app.float.profile_title_stats_height');
      }
      // 显式单位资源的 getNumber 返回 PX；先恢复原始字号，再应用配置缩放。
      const titleLine: number = uiContext.px2vp(context.resourceManager.getNumber($r('app.float.type_title_line_height').id));
      const metadataLine: number = uiContext.px2vp(context.resourceManager.getNumber($r('app.float.type_metadata_line_height').id));
      const gap: number = uiContext.px2vp(context.resourceManager.getNumber($r('app.float.label_gap').id));
      const minimum: number = uiContext.px2vp(context.resourceManager.getNumber($r('app.float.profile_title_stats_height').id));
      return this.statisticsHeight(titleLine, metadataLine, gap, minimum);
    } catch (error) {
      console.warn('AppTypographyMetrics.profileStatsHeight failed');
      return $r('app.float.profile_title_stats_height');
    }
  }
}

export const appTypographyMetrics: AppTypographyMetrics = new AppTypographyMetrics();
