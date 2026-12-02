import { describe, it, expect } from '@ohos/hypium';
import { ImageWorkQueue } from '../../../main/ets/service/ImageWorkQueue';
import { MediaRequestCancellation } from '../../../main/ets/service/MediaRequestCancellation';

export default function imageWorkQueueTest(): void {
  describe('ImageWorkQueue', (): void => {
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
