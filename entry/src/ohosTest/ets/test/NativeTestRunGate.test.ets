import { describe, expect, it } from '@ohos/hypium';
import { NativeTestRunGate, NativeTestScreenOn, NativeTestWindowLease } from '../testrunner/NativeTestRunGate';

class ScreenOnFixture implements NativeTestScreenOn {
  readonly calls: boolean[] = [];
  private finish: () => void = (): void => {};
  readonly pending: Promise<void> = new Promise<void>((resolve): void => { this.finish = resolve; });
  fail: boolean = false;
  async setWindowKeepScreenOn(keep: boolean): Promise<void> {
    this.calls.push(keep);
    if (keep && this.fail) { throw new Error('fixture preparation failure'); }
    if (keep) { await this.pending; }
  }
  ready(): void { this.finish(); }
}

export default function nativeTestRunGateTest(): void {
  describe('NativeTestRunGate', (): void => {
    it('late_content_after_release_never_accesses_or_enables_a_window', 0, async (): Promise<void> => {
      const lease: NativeTestWindowLease = new NativeTestWindowLease(); let accessed: number = 0;
      lease.release();
      expect(await lease.prepare((): NativeTestScreenOn => { accessed++; return new ScreenOnFixture(); })).assertFalse();
      expect(accessed).assertEqual(0);
    });
    it('release_during_pending_enable_reverts_late_keep_screen_on', 0, async (): Promise<void> => {
      const old: NativeTestWindowLease = new NativeTestWindowLease(); const target: ScreenOnFixture = new ScreenOnFixture();
      const pending: Promise<boolean> = old.prepare((): NativeTestScreenOn => target); old.release();
      const next: NativeTestWindowLease = new NativeTestWindowLease(); const nextTarget: ScreenOnFixture = new ScreenOnFixture();
      nextTarget.ready(); expect(await next.prepare((): NativeTestScreenOn => nextTarget)).assertTrue();
      target.ready(); expect(await pending).assertFalse(); expect(target.calls.join(',')).assertEqual('true,false,false');
      expect(nextTarget.calls.join(',')).assertEqual('true'); next.release(); expect(nextTarget.calls.join(',')).assertEqual('true,false');
    });
    it('preparation_failure_releases_the_captured_window', 0, async (): Promise<void> => {
      const lease: NativeTestWindowLease = new NativeTestWindowLease(); const target: ScreenOnFixture = new ScreenOnFixture(); target.fail = true;
      expect(await lease.prepare((): NativeTestScreenOn => target)).assertFalse(); expect(target.calls.join(',')).assertEqual('true,false');
    });
    it('content_loaded_without_shown_never_starts_tests', 0, (): void => {
      const gate: NativeTestRunGate = new NativeTestRunGate(); expect(gate.contentReady()).assertFalse();
      expect(gate.started).assertFalse(); expect(gate.shown()).assertTrue();
    });
    it('shown_before_content_also_waits_for_content', 0, (): void => {
      const gate: NativeTestRunGate = new NativeTestRunGate(); expect(gate.shown()).assertFalse();
      expect(gate.contentReady()).assertTrue(); expect(gate.started).assertTrue();
    });
    it('duplicate_callbacks_start_exactly_once', 0, (): void => {
      const gate: NativeTestRunGate = new NativeTestRunGate(); gate.contentReady(); gate.shown();
      expect(gate.shown()).assertFalse(); expect(gate.contentReady()).assertFalse();
    });
    it('hidden_before_content_does_not_reuse_an_old_shown_event', 0, (): void => {
      const gate: NativeTestRunGate = new NativeTestRunGate(); gate.shown(); gate.hidden();
      expect(gate.contentReady()).assertFalse(); expect(gate.shown()).assertTrue();
    });
    it('destroyed_before_readiness_rejects_late_callbacks', 0, (): void => {
      const gate: NativeTestRunGate = new NativeTestRunGate(); expect(gate.close()).assertTrue();
      expect(gate.contentReady()).assertFalse(); expect(gate.shown()).assertFalse(); expect(gate.started).assertFalse();
    });
    it('destroyed_after_start_never_restarts', 0, (): void => {
      const gate: NativeTestRunGate = new NativeTestRunGate(); gate.contentReady(); gate.shown(); gate.close();
      expect(gate.contentReady()).assertFalse(); expect(gate.shown()).assertFalse();
    });
    it('failure_or_destroy_can_be_reported_only_once', 0, (): void => {
      const gate: NativeTestRunGate = new NativeTestRunGate(); expect(gate.close()).assertTrue(); expect(gate.close()).assertFalse();
    });
    it('state_diagnostic_distinguishes_not_shown_from_running', 0, (): void => {
      const gate: NativeTestRunGate = new NativeTestRunGate(); gate.contentReady();
      expect(gate.diagnostic()).assertEqual('contentReady=true shown=false started=false closed=false');
      gate.shown(); expect(gate.diagnostic()).assertEqual('contentReady=true shown=true started=true closed=false');
    });
    it('timeout_closure_prevents_an_eventual_show_from_starting', 0, (): void => {
      const gate: NativeTestRunGate = new NativeTestRunGate(); gate.contentReady(); gate.close();
      expect(gate.shown()).assertFalse(); expect(gate.diagnostic().includes('closed=true')).assertTrue();
    });
  });
}
