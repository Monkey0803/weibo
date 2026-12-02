import { describe, expect, it } from '@ohos/hypium';
import { NoticeKind, NoticeRequest } from '../../../main/ets/service/NotificationService';
import { NoticePresentation, NoticePresentationPort, NoticeScheduler } from '../../../main/ets/service/shell/NoticePresentation';
import { Result } from '../../../main/ets/model/WeiboModels';
import { TestResultQueue } from './TestResultQueue';

class NoticeFixtureError extends Error { code: number = 42; }
class NoticeTestScheduler implements NoticeScheduler {
  readonly actions: Map<number, () => void> = new Map<number, () => void>();
  readonly durations: number[] = [];
  readonly cancelled: number[] = [];
  schedule(action: () => void, duration: number): number {
    this.durations.push(duration); const id: number = this.durations.length; this.actions.set(id, action); return id;
  }
  cancel(id: number): void { this.cancelled.push(id); }
  fire(id: number): void { this.actions.get(id)?.(); }
}
class NoticeTestPort implements NoticePresentationPort {
  readonly responses: TestResultQueue<number> = new TestResultQueue<number>();
  readonly generations: number[] = [];
  readonly closed: number[] = [];
  readonly fallbacks: NoticeRequest[] = [];
  readonly events: string[] = [];
  failClose: boolean = false;
  async open(_request: NoticeRequest, generation: number): Promise<number> {
    this.generations.push(generation); const result: Result<number> = await this.responses.next();
    if (result.data === undefined) { throw new NoticeFixtureError('fixture'); } return result.data;
  }
  close(id: number): void { this.events.push('close:' + id); this.closed.push(id); if (this.failClose) { throw new NoticeFixtureError('fixture close'); } }
  fallback(request: NoticeRequest): void { this.fallbacks.push(request); }
}
class NoticeFixture {
  readonly port: NoticeTestPort = new NoticeTestPort();
  readonly scheduler: NoticeTestScheduler = new NoticeTestScheduler();
  readonly presenter: NoticePresentation = new NoticePresentation(this.port, this.scheduler);
  request(action?: () => void): NoticeRequest { return new NoticeRequest('synthetic notice', NoticeKind.INFO, 1234, 'action', action); }
  async show(id: number): Promise<void> { this.port.responses.enqueue(Result.ok<number>(id)); await this.presenter.present(this.request()); }
}

export default function noticePresentationTest(): void {
  describe('NoticePresentation', (): void => {
    it('present_and_dismiss_preserve_duration_handle_and_timer_ownership', 0, async (): Promise<void> => {
      const f: NoticeFixture = new NoticeFixture(); await f.show(7);
      expect(f.presenter.accepts(f.port.generations[0])).assertTrue(); expect(f.scheduler.durations[0]).assertEqual(1234);
      f.presenter.dismiss(); expect(f.port.closed.join(',')).assertEqual('7'); expect(f.scheduler.cancelled.join(',')).assertEqual('1');
      f.presenter.dismiss(); expect(f.port.closed.length).assertEqual(1);
    });
    it('late_open_after_replacement_closes_only_its_own_handle', 0, async (): Promise<void> => {
      const f: NoticeFixture = new NoticeFixture(); const late = f.port.responses.defer(); const opening = f.presenter.present(f.request());
      await f.show(8); late.finish(Result.ok<number>(7)); await opening;
      expect(f.port.closed.join(',')).assertEqual('7'); expect(f.scheduler.durations.length).assertEqual(1);
      f.presenter.dismiss(); expect(f.port.closed.join(',')).assertEqual('7,8');
    });
    it('disposal_invalidates_open_and_does_not_create_a_late_timer', 0, async (): Promise<void> => {
      const f: NoticeFixture = new NoticeFixture(); const late = f.port.responses.defer(); const opening = f.presenter.present(f.request());
      f.presenter.dismiss(); late.finish(Result.ok<number>(7)); await opening;
      expect(f.port.closed.join(',')).assertEqual('7'); expect(f.scheduler.durations.length).assertEqual(0);
    });
    it('old_disappear_cannot_clear_a_new_dialog_or_timer', 0, async (): Promise<void> => {
      const f: NoticeFixture = new NoticeFixture(); await f.show(7); const old: number = f.port.generations[0]; await f.show(8);
      f.presenter.disappeared(old); f.presenter.dismiss();
      expect(f.port.closed.join(',')).assertEqual('7,8'); expect(f.scheduler.cancelled.join(',')).assertEqual('1,2');
    });
    it('current_disappear_releases_timer_and_prevents_duplicate_close', 0, async (): Promise<void> => {
      const f: NoticeFixture = new NoticeFixture(); await f.show(7); f.presenter.disappeared(f.port.generations[0]); f.presenter.dismiss();
      expect(f.port.closed.length).assertEqual(0); expect(f.scheduler.cancelled.join(',')).assertEqual('1');
    });
    it('action_is_one_shot_and_runs_after_close', 0, async (): Promise<void> => {
      const f: NoticeFixture = new NoticeFixture(); f.port.responses.enqueue(Result.ok<number>(7));
      await f.presenter.present(f.request((): void => { f.port.events.push('action'); }));
      const generation: number = f.port.generations[0]; f.presenter.performAction(generation); f.presenter.performAction(generation);
      expect(f.port.events.join(',')).assertEqual('close:7,action');
    });
    it('old_action_cannot_run_after_a_new_notice', 0, async (): Promise<void> => {
      const f: NoticeFixture = new NoticeFixture(); let calls: number = 0; f.port.responses.enqueue(Result.ok<number>(7));
      await f.presenter.present(f.request((): void => { calls++; })); const old: number = f.port.generations[0]; await f.show(8);
      f.presenter.performAction(old); expect(calls).assertEqual(0); expect(f.port.closed.join(',')).assertEqual('7');
    });
    it('action_without_callback_still_dismisses', 0, async (): Promise<void> => {
      const f: NoticeFixture = new NoticeFixture(); await f.show(7); f.presenter.performAction(f.port.generations[0]);
      expect(f.port.closed.join(',')).assertEqual('7');
    });
    it('timeout_dismisses_and_invalidates_the_session', 0, async (): Promise<void> => {
      const f: NoticeFixture = new NoticeFixture(); await f.show(7); f.scheduler.fire(1);
      expect(f.port.closed.join(',')).assertEqual('7'); expect(f.presenter.accepts(f.port.generations[0])).assertFalse();
    });
    it('cancelled_old_timer_cannot_dismiss_the_new_notice', 0, async (): Promise<void> => {
      const f: NoticeFixture = new NoticeFixture(); await f.show(7); await f.show(8); f.scheduler.fire(1);
      expect(f.port.closed.join(',')).assertEqual('7'); f.scheduler.fire(2); expect(f.port.closed.join(',')).assertEqual('7,8');
    });
    it('open_failure_uses_plain_fallback_only_for_the_current_request', 0, async (): Promise<void> => {
      const f: NoticeFixture = new NoticeFixture(); const request: NoticeRequest = f.request();
      f.port.responses.enqueue(Result.fail<number>('fixture')); await f.presenter.present(request);
      expect(f.port.fallbacks[0] === request).assertTrue(); expect(f.scheduler.durations.length).assertEqual(0);
    });
    it('stale_open_failure_never_falls_back_over_new_content', 0, async (): Promise<void> => {
      const f: NoticeFixture = new NoticeFixture(); const late = f.port.responses.defer(); const opening = f.presenter.present(f.request());
      await f.show(8); late.finish(Result.fail<number>('fixture')); await opening;
      expect(f.port.fallbacks.length).assertEqual(0); expect(f.scheduler.durations.length).assertEqual(1);
    });
    it('close_failure_still_releases_timer_and_invalidates_callbacks', 0, async (): Promise<void> => {
      const f: NoticeFixture = new NoticeFixture(); await f.show(7); f.port.failClose = true; f.presenter.dismiss();
      expect(f.scheduler.cancelled.join(',')).assertEqual('1'); expect(f.presenter.accepts(f.port.generations[0])).assertFalse();
      f.presenter.dismiss(); expect(f.port.closed.length).assertEqual(1);
    });
  });
}
