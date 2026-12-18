import { describe, it, expect } from '@ohos/hypium';
import { ImageWorkQueue } from '../../../main/ets/service/ImageWorkQueue';
import { MediaRequestCancellation } from '../../../main/ets/service/MediaRequestCancellation';

export default function imageWorkQueueTest(): void {
  describe('ImageWorkQueue', (): void => {
    it('dense_visible_grid_keeps_every_request_and_two_active_slots', 0, async (): Promise<void> => {
      const queue = new ImageWorkQueue();
      const releases: (() => void)[] = [];
      let active: number = 0;
      let peak: number = 0;
      const jobs: Promise<number>[] = [];
      for (let index: number = 0; index < 80; index++) {
        jobs.push(queue.run<number>(async (): Promise<number> => {
          active++; peak = Math.max(peak, active);
          if (index < 2) { await new Promise<void>((resolve): void => { releases.push(resolve); }); }
          active--; return index;
        }, new MediaRequestCancellation(), -1));
      }
      releases.forEach((release: () => void): void => release());
      const results: number[] = await Promise.all<number>(jobs);
      expect(results.filter((result: number): boolean => result >= 0).length).assertEqual(80);
      expect(peak).assertEqual(2);
    });
    it('full_visible_queue_rejects_prefetch_without_evicting_visible_work', 0, async (): Promise<void> => {
      const queue = new ImageWorkQueue();
      const releases: (() => void)[] = [];
      const jobs: Promise<number>[] = [];
      for (let index: number = 0; index < 40; index++) {
        jobs.push(queue.run<number>(async (): Promise<number> => {
          if (index < 2) { await new Promise<void>((resolve): void => { releases.push(resolve); }); }
          return index;
        }, new MediaRequestCancellation(), -1));
      }
      let prefetched: boolean = false;
      expect(await queue.run<number>(async (): Promise<number> => { prefetched = true; return 1; },
        new MediaRequestCancellation(), -1, 1)).assertEqual(-1);
      releases.forEach((release: () => void): void => release());
      expect((await Promise.all<number>(jobs)).filter((result: number): boolean => result >= 0).length).assertEqual(40);
      expect(prefetched).assertFalse();
    });
    it('prefetch_reserves_visible_slot_and_cancelled_queue_never_runs', 0, async (): Promise<void> => {
      const queue = new ImageWorkQueue();
      let finish: () => void = (): void => {};
      let prefetched: number = 0;
      const first = queue.run<void>(() => new Promise<void>((resolve): void => { finish = resolve; }), new MediaRequestCancellation(), undefined, 1);
      const cancelled = new MediaRequestCancellation();
      const second = queue.run<number>(async (): Promise<number> => { prefetched++; return 1; }, cancelled, 0, 1);
      const visible = await queue.run<number>(async (): Promise<number> => 2, new MediaRequestCancellation(), 0);
      expect(visible).assertEqual(2); expect(prefetched).assertEqual(0);
      cancelled.cancel(); finish(); await first; expect(await second).assertEqual(0); expect(prefetched).assertEqual(0);
    });
    it('running_decode_finishes_before_returning_ownership_on_cancel', 0, async (): Promise<void> => {
      const queue = new ImageWorkQueue(); const token = new MediaRequestCancellation();
      let finish: (value: number) => void = (): void => {};
      const work = queue.run<number>(() => new Promise<number>((resolve): void => { finish = resolve; }), token, 0);
      token.cancel(); finish(7);
      expect(await work).assertEqual(7);
    });
  });
}
