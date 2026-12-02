import { describe, expect, it } from '@ohos/hypium';
import { DeviceService } from '../../../main/ets/service/DeviceService';
import { CommonConstants } from '../../../main/ets/common/constants/CommonConstants';

export default function deviceServiceTest() {
  describe('DeviceServiceNavigationLayout', () => {
    it('follows_the_actual_breakpoint_without_a_fullscreen_owner', 0, () => {
      const service: DeviceService = new DeviceService();
      service.updateViewport(839, 600);
      expect(service.navigationWide).assertFalse();
      service.updateViewport(840, 600);
      expect(service.navigationWide).assertTrue();
      service.updateViewport(400, 900);
      expect(service.navigationWide).assertFalse();
    });

    it('keeps_the_host_while_actual_window_dimensions_change', 0, () => {
      const service: DeviceService = new DeviceService();
      service.updateViewport(400, 900);
      const owner: number = service.acquireNavigationLayout();
      service.updateViewport(900, 400);
      expect(service.windowWidthVp).assertEqual(900);
      expect(service.windowHeightVp).assertEqual(400);
      expect(service.wide).assertTrue();
      expect(service.navigationWide).assertFalse();
      service.releaseNavigationLayout(owner);
      expect(service.navigationWide).assertTrue();
    });

    it('waits_for_the_last_owner_and_ignores_duplicate_or_unknown_releases', 0, () => {
      const service: DeviceService = new DeviceService();
      service.updateViewport(400, 900);
      const first: number = service.acquireNavigationLayout();
      const second: number = service.acquireNavigationLayout();
      service.updateViewport(900, 400);
      service.releaseNavigationLayout(first);
      service.releaseNavigationLayout(first);
      service.releaseNavigationLayout(0);
      service.releaseNavigationLayout(-1);
      expect(service.navigationWide).assertFalse();
      service.releaseNavigationLayout(second);
      expect(service.navigationWide).assertTrue();
    });

    it('keeps_a_wide_host_and_adopts_the_latest_size_after_release', 0, () => {
      const service: DeviceService = new DeviceService();
      service.updateViewport(1024, 600);
      const owner: number = service.acquireNavigationLayout();
      service.updateViewport(400, 900);
      expect(service.navigationWide).assertTrue();
      service.updateViewport(600, 840);
      service.releaseNavigationLayout(owner);
      expect(service.navigationWide).assertFalse();
      expect(service.windowWidthVp).assertEqual(600);
    });

    it('clears_locks_on_window_destruction_and_rejects_stale_owners', 0, () => {
      const service: DeviceService = new DeviceService();
      service.updateViewport(400, 900);
      const oldOwner: number = service.acquireNavigationLayout();
      service.updateViewport(900, 400);
      service.detach();
      expect(service.navigationWide).assertTrue();
      service.updateViewport(400, 900);
      const newOwner: number = service.acquireNavigationLayout();
      expect(newOwner > oldOwner).assertTrue();
      service.updateViewport(900, 400);
      service.releaseNavigationLayout(oldOwner);
      expect(service.navigationWide).assertFalse();
      service.releaseNavigationLayout(newOwner);
      expect(service.navigationWide).assertTrue();
    });

    it('flushes_a_pending_portrait_resize_before_releasing_the_host', 0, () => {
      const service: DeviceService = new DeviceService();
      service.updateViewport(400, 900);
      const owner: number = service.acquireNavigationLayout();
      service.updateViewport(900, 400);
      service.scheduleViewport(400, 900);
      expect(service.wide).assertTrue();
      service.releaseNavigationLayout(owner);
      expect(service.wide).assertFalse();
      expect(service.navigationWide).assertFalse();
      expect(service.windowWidthVp).assertEqual(400);
    });

    it('drops_pending_resizes_when_the_window_is_destroyed', 0, async (): Promise<void> => {
      const service: DeviceService = new DeviceService();
      service.updateViewport(400, 900);
      const owner: number = service.acquireNavigationLayout();
      service.scheduleViewport(900, 400);
      service.detach();
      service.releaseNavigationLayout(owner);
      await new Promise<void>((resolve: () => void): void => {
        setTimeout(resolve, CommonConstants.WINDOW_SIZE_DEBOUNCE_MS + 50);
      });
      expect(service.wide).assertFalse();
      expect(service.navigationWide).assertFalse();
      expect(service.windowWidthVp).assertEqual(400);
    });

    it('waits_for_the_window_to_reach_the_original_navigation_layout', 0, async (): Promise<void> => {
      const service: DeviceService = new DeviceService();
      service.updateViewport(400, 900);
      const owner: number = service.acquireNavigationLayout();
      service.updateViewport(900, 400);
      let settled: boolean = false;
      const waiting: Promise<void> = service.waitForNavigationLayout(owner);
      waiting.then((): void => { settled = true; });
      await Promise.resolve();
      expect(settled).assertFalse();
      expect(service.navigationWide).assertFalse();
      service.updateViewport(400, 900);
      await Promise.resolve();
      expect(settled).assertTrue();
      await waiting;
      service.releaseNavigationLayout(owner);
      expect(service.navigationWide).assertFalse();
    });

    it('finishes_layout_waiters_when_the_window_is_destroyed', 0, async (): Promise<void> => {
      const service: DeviceService = new DeviceService();
      service.updateViewport(400, 900);
      const owner: number = service.acquireNavigationLayout();
      service.updateViewport(900, 400);
      const waiting: Promise<void> = service.waitForNavigationLayout(owner);
      service.detach();
      await waiting;
      service.updateViewport(400, 900);
      const nextOwner: number = service.acquireNavigationLayout();
      service.updateViewport(900, 400);
      service.releaseNavigationLayout(owner);
      expect(service.navigationWide).assertFalse();
      service.releaseNavigationLayout(nextOwner);
      expect(service.navigationWide).assertTrue();
    });

    it('bounds_waiting_when_the_actual_window_permanently_changes_layout', 0, async (): Promise<void> => {
      const service: DeviceService = new DeviceService();
      service.updateViewport(400, 900);
      const owner: number = service.acquireNavigationLayout();
      service.updateViewport(900, 400);
      await service.waitForNavigationLayout(owner);
      service.releaseNavigationLayout(owner);
      expect(service.navigationWide).assertTrue();
    });
  });
}
