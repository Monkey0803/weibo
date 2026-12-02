import { describe, it, expect } from '@ohos/hypium';
import { AnimatedFrameBudget } from '../../../main/ets/service/AnimatedFrameBudget';

export default function animatedFrameBudgetTest(): void {
  describe('AnimatedFrameBudget', (): void => {
    it('twenty_seven_frames_never_round_above_twenty_four_mib', 0, (): void => {
      const limit: number = 24 * 1024 * 1024;
      const budget = new AnimatedFrameBudget(limit);
      const request = budget.reserve(720, 760, 27, 2832, limit);
      expect(request !== undefined).assertTrue();
      if (request === undefined) { return; }
      expect(request.plan.bytes <= limit).assertTrue();
      expect(request.commit(request.plan.bytes)).assertTrue();
      expect(budget.heldBytes()).assertEqual(request.plan.bytes);
      request.release(); request.release(); expect(budget.available()).assertEqual(limit);
    });
    it('concurrent_reservations_use_remaining_global_memory', 0, (): void => {
      const budget = new AnimatedFrameBudget(24000000);
      const first = budget.reserve(360, 360, 40, 360, 12000000);
      const second = budget.reserve(720, 760, 27, 2832, 24000000);
      expect(first !== undefined && second !== undefined).assertTrue();
      if (first === undefined || second === undefined) { return; }
      expect(first.plan.bytes + second.plan.bytes <= 24000000).assertTrue();
      expect(first.commit(first.plan.bytes)).assertTrue();
      expect(second.commit(second.plan.bytes)).assertTrue();
      expect(budget.heldBytes() <= 24000000).assertTrue();
      second.release(); first.release(); expect(budget.available()).assertEqual(24000000);
    });
    it('failed_or_cancelled_reservations_release_without_consuming_budget', 0, (): void => {
      const budget = new AnimatedFrameBudget(4096);
      const first = budget.reserve(100, 100, 10, 100, 4096);
      expect(first !== undefined).assertTrue();
      if (first === undefined) { return; }
      expect(first.commit(8192)).assertFalse();
      first.release(); expect(budget.available()).assertEqual(4096);
      expect(budget.reserve(100, 100, 2000, 100, 4096)).assertUndefined();
    });
    it('extreme_aspect_ratio_and_second_commit_stay_bounded', 0, (): void => {
      const budget = new AnimatedFrameBudget(4000);
      const request = budget.reserve(1, 1000000, 10, 100000, 4000);
      expect(request !== undefined).assertTrue();
      if (request === undefined) { return; }
      expect(request.plan.bytes <= 4000).assertTrue();
      expect(request.commit(request.plan.bytes)).assertTrue();
      expect(request.commit(request.plan.bytes)).assertFalse();
      request.release(); expect(budget.available()).assertEqual(4000);
    });
  });
}
