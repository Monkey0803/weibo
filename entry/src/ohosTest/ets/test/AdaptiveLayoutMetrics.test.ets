import { describe, it, expect } from '@ohos/hypium';
import { AppTypographyMetrics } from '../../../main/ets/common/styles/AppTypographyMetrics';
import { AdaptiveLayoutMetrics } from '../../../main/ets/service/AdaptiveLayoutMetrics';

export default function adaptiveLayoutMetricsTest() {
  describe('AdaptiveLayoutMetrics', () => {
    it('reserves_equal_label_slots_and_full_action_targets', 0, () => {
      expect(AdaptiveLayoutMetrics.needsHomeMenu(312, 44, 78, 8)).assertTrue();
      expect(AdaptiveLayoutMetrics.needsHomeMenu(312, 44, 36, 8)).assertFalse();
      expect(AdaptiveLayoutMetrics.needsHomeMenu(364, 44, 78, 8)).assertFalse();
      expect(AdaptiveLayoutMetrics.needsHomeMenu(363, 44, 78, 8)).assertTrue();
    });

    it('stacks_post_metrics_for_constrained_width_or_large_text', 0, () => {
      expect(AdaptiveLayoutMetrics.stackPostMetrics(395 / 44, 1)).assertTrue();
      expect(AdaptiveLayoutMetrics.stackPostMetrics(396 / 44, 1)).assertFalse();
      expect(AdaptiveLayoutMetrics.stackPostMetrics(640 / 44, 1.75)).assertTrue();
      expect(AdaptiveLayoutMetrics.stackPostMetrics(0 / 44, 1)).assertFalse();
    });

    it('caps_single_media_and_video_by_window_height', 0, () => {
      expect(AdaptiveLayoutMetrics.singleImageHeight(240, 320)).assertEqual(160);
      expect(AdaptiveLayoutMetrics.videoHeight(240, 320, false)).assertEqual(128);
      expect(AdaptiveLayoutMetrics.videoHeight(260, 320, true)).assertEqual(192);
      expect(AdaptiveLayoutMetrics.videoHeight(240, 0, false)).assertEqual(240);
    });

    it('keeps_grid_rows_inside_height_ratios', 0, () => {
      expect(AdaptiveLayoutMetrics.gridHeight(112, 1600, 1)).assertEqual(160);
      expect(AdaptiveLayoutMetrics.gridHeight(228, 320, 2)).assertEqual(192);
      expect(AdaptiveLayoutMetrics.gridHeight(344, 320, 3)).assertEqual(192);
    });

    it('constrains_dialogs_to_the_current_window', 0, () => {
      expect(AdaptiveLayoutMetrics.dialogMaxHeight(500)).assertEqual(400);
    });
    it('reserves_scaled_input_line_and_vertical_padding', 0, () => {
      const metrics: AppTypographyMetrics = new AppTypographyMetrics();
      metrics.fontScale = 1.75;
      expect(metrics.textInputHeight(24, 16, 48)).assertEqual(74);
      expect(metrics.textInputHeight(24, 8, 48)).assertEqual(58);
      expect(metrics.textInputHeight(24, 16, 48, 3)).assertEqual(158);
    });

    it('keeps_default_input_minimum_and_scales_with_font_changes', 0, () => {
      const metrics: AppTypographyMetrics = new AppTypographyMetrics();
      expect(metrics.textInputHeight(24, 8, 48)).assertEqual(48);
      metrics.fontScale = 1.3;
      expect(Math.abs(metrics.textInputHeight(24, 16, 48, 3) - 125.6) < 0.001).assertTrue();
      metrics.fontScale = 2;
      expect(metrics.textInputHeight(24, 16, 48, 3)).assertEqual(176);
    });

    it('nine_attachments_do_not_compress_editor_below_font_budget', 0, () => {
      const grid: number = AdaptiveLayoutMetrics.attachmentGridHeight(9, 3, 96, 4);
      expect(AdaptiveLayoutMetrics.editorHeight(360, grid, 12, 158)).assertEqual(158);
      expect(AdaptiveLayoutMetrics.editorHeight(160, grid, 12, 158)).assertEqual(158);
    });

    it('editor_uses_spare_viewport_and_does_not_reserve_empty_grid_gap', 0, () => {
      expect(AdaptiveLayoutMetrics.editorHeight(600, 296, 12, 104)).assertEqual(292);
      expect(AdaptiveLayoutMetrics.editorHeight(600, 0, 12, 104)).assertEqual(600);
    });

  });
}
