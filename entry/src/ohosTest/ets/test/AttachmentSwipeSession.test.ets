import { describe, it, expect } from '@ohos/hypium';
import { AttachmentSwipeSession } from '../../../main/ets/service/AttachmentSwipeSession';
import { ImageViewport } from '../../../main/ets/service/ImageViewport';

export default function attachmentSwipeSessionTest(): void {
  describe('AttachmentSwipeSession', (): void => {
    it('fit_image_switches_in_both_directions_at_threshold_once', 0, (): void => {
      const swipe = new AttachmentSwipeSession();
      swipe.begin(400, 0, 0);
      expect(swipe.finish(-60, 0, 1, 3)).assertEqual(1);
      expect(swipe.finish(-200, 0, 1, 3)).assertEqual(0);
      swipe.begin(400, 0, 0);
      expect(swipe.finish(60, 0, 1, 3)).assertEqual(-1);
      swipe.begin(400, 0, 0);
      expect(swipe.finish(-59, 0, 1, 3)).assertEqual(0);
    });
    it('single_image_and_outer_edges_do_not_wrap', 0, (): void => {
      const swipe = new AttachmentSwipeSession();
      swipe.begin(400, 0, 0); expect(swipe.finish(400, 0, 0, 3)).assertEqual(0);
      swipe.begin(400, 0, 0); expect(swipe.finish(-400, 0, 2, 3)).assertEqual(0);
      swipe.begin(400, 0, 0); expect(swipe.finish(-400, 0, 0, 1)).assertEqual(0);
      swipe.begin(400, 0, 0); expect(swipe.finish(-400, 0, -1, 3)).assertEqual(0);
    });
    it('vertical_and_diagonal_drags_do_not_switch', 0, (): void => {
      const swipe = new AttachmentSwipeSession();
      swipe.begin(400, 0, 0); expect(swipe.finish(0, 400, 1, 3)).assertEqual(0);
      swipe.begin(400, 0, 0); expect(swipe.finish(-90, 60, 1, 3)).assertEqual(0);
      swipe.begin(400, 0, 0); expect(swipe.finish(-91, 60, 1, 3)).assertEqual(1);
    });
    it('zoomed_image_consumes_distance_to_edge_before_switching', 0, (): void => {
      const viewport = new ImageViewport();
      viewport.viewportWidth = 400; viewport.viewportHeight = 800;
      viewport.sourceWidth = 800; viewport.sourceHeight = 800;
      viewport.begin(); viewport.zoom(2, 200, 400); viewport.clamp();
      expect(viewport.horizontalLimit()).assertEqual(200);
      const swipe = new AttachmentSwipeSession();
      swipe.begin(400, viewport.offsetX, viewport.horizontalLimit());
      expect(swipe.finish(-259, 0, 1, 3)).assertEqual(0);
      swipe.begin(400, viewport.offsetX, viewport.horizontalLimit());
      expect(swipe.finish(-260, 0, 1, 3)).assertEqual(1);
      swipe.begin(400, 100, viewport.horizontalLimit());
      expect(swipe.finish(160, 0, 1, 3)).assertEqual(-1);
      swipe.begin(400, -200, viewport.horizontalLimit());
      expect(swipe.finish(-60, 0, 1, 3)).assertEqual(1);
    });
    it('reversal_uses_final_displacement_not_previous_edge_contact', 0, (): void => {
      const swipe = new AttachmentSwipeSession();
      swipe.begin(400, -200, 200);
      expect(swipe.finish(120, 0, 1, 3)).assertEqual(0);
      swipe.begin(400, -200, 200);
      expect(swipe.finish(460, 0, 1, 3)).assertEqual(-1);
    });
    it('cancel_blocks_pinch_stale_end_and_allows_a_fresh_gesture', 0, (): void => {
      const swipe = new AttachmentSwipeSession();
      swipe.begin(400, 0, 0); swipe.cancel();
      expect(swipe.finish(-400, 0, 1, 3)).assertEqual(0);
      swipe.begin(400, 0, 0);
      expect(swipe.finish(-400, 0, 1, 3)).assertEqual(1);
    });
    it('invalid_geometry_cannot_switch_and_narrow_images_have_zero_pan_budget', 0, (): void => {
      const swipe = new AttachmentSwipeSession();
      swipe.begin(0, 0, 0); expect(swipe.finish(-60, 0, 1, 3)).assertEqual(0);
      swipe.begin(400, 0, -1); expect(swipe.finish(-60, 0, 1, 3)).assertEqual(0);
      swipe.begin(400, 0, 0); expect(swipe.finish(Number.NaN, 0, 1, 3)).assertEqual(0);
      const viewport = new ImageViewport();
      viewport.viewportWidth = 400; viewport.viewportHeight = 400;
      viewport.sourceWidth = 100; viewport.sourceHeight = 800;
      viewport.scale = 2;
      expect(viewport.horizontalLimit()).assertEqual(0);
      swipe.begin(320, 0, viewport.horizontalLimit());
      expect(swipe.finish(-48, 0, 1, 3)).assertEqual(1);
    });
  });
}
