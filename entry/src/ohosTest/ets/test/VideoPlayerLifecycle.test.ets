import { VideoPictureSession } from '../../../main/ets/service/VideoPictureSession';
import { describe, expect, it } from '@ohos/hypium';
import { VideoFullscreenSession } from '../../../main/ets/service/VideoFullscreenSession';
import { VideoFullscreenPhase, formatVideoPlaybackTime, acceptsVideoProgressChange,
  videoProgressCommittedPosition } from '../../../main/ets/service/VideoPlaybackPolicy';
import { VideoProgressBinding, VideoProgressBindOutcome, VideoRestoreScheduler } from '../../../main/ets/service/VideoProgressBinding';
import { VideoProgressIdentity, VideoProgressService, VideoProgressStorage } from '../../../main/ets/service/VideoProgressService';
import { VideoProgressConstants } from '../../../main/ets/common/constants/VideoProgressConstants';

class RestoreTestScheduler extends VideoRestoreScheduler {
  private tasks: Map<number, () => void> = new Map<number, () => void>();
  latest: number = 0;
  lastDelay: number = 0;
  schedule(action: () => void, delayMs: number): number {
    const id: number = ++this.latest;
    this.tasks.set(id, action);
    this.lastDelay = delayMs;
    return id;
  }
  cancel(timer: number): void { this.tasks.delete(timer); }
  run(timer: number): void {
    const action: (() => void) | undefined = this.tasks.get(timer);
    this.tasks.delete(timer);
    if (action !== undefined) { action(); }
  }
  pending(): number { return this.tasks.size; }
}

class BindingTestDisk implements VideoProgressStorage {
  value: string = '';
  async load(): Promise<string> { return this.value; }
  async save(value: string): Promise<void> { this.value = value; }
}

class BindingDeferredDisk extends BindingTestDisk {
  private complete: (value: string) => void = (_value: string): void => {};
  private readonly result: Promise<string>;
  loads: number = 0;
  constructor() {
    super();
    this.result = new Promise<string>((resolve: (value: string) => void): void => { this.complete = resolve; });
  }
  async load(): Promise<string> { this.loads++; return await this.result; }
  finish(): void { this.complete(''); }
}

function bindingTestIdentity(id: string = 'video-a'): VideoProgressIdentity {
  return new VideoProgressIdentity(id, '', 'https://example.com/' + id);
}

async function bindTestProgress(binding: VideoProgressBinding, disk: VideoProgressStorage,
  id: string = 'video-a'): Promise<VideoProgressBindOutcome> {
  return await binding.load((): VideoProgressStorage => disk,
    (): VideoProgressIdentity => bindingTestIdentity(id), (): boolean => true,
    (_outcome: VideoProgressBindOutcome): void => {});
}

export default function videoPlayerLifecycleTest(): void {
  describe('VideoPictureSession', (): void => {
    it('single_handoff_returns_position_once_and_can_restart_after_failure', 0, (): void => {
      const session = new VideoPictureSession();
      let calls = 0;
      let position = 0;
      const done = (seconds: number, failed: boolean): void => {
        calls++;
        position = seconds;
        expect(failed).assertTrue();
      };
      session.begin(42, done);
      session.begin(77, done);
      session.stop(true);
      session.stop(true);
      expect(calls).assertEqual(1);
      expect(position).assertEqual(42);
      expect(session.mounted).assertFalse();
      session.begin(99, done);
      session.stop(false, true, false);
      expect(calls).assertEqual(1);
      expect(session.mounted).assertFalse();
    });
  });
  describe('VideoPlaybackPolicyBoundaries', () => {
    it('formats_invalid_fractional_and_hour_boundaries_without_ui_imports', 0, (): void => {
      expect(formatVideoPlaybackTime(Number.NaN)).assertEqual('0:00');
      expect(formatVideoPlaybackTime(Number.POSITIVE_INFINITY)).assertEqual('0:00');
      expect(formatVideoPlaybackTime(0)).assertEqual('0:00');
      expect(formatVideoPlaybackTime(59.99)).assertEqual('0:59');
      expect(formatVideoPlaybackTime(3600)).assertEqual('1:00:00');
    });
    it('accepts_only_prepared_user_gestures_and_commits_native_position_during_drag', 0, (): void => {
      expect(acceptsVideoProgressChange(SliderChangeMode.End, false, true)).assertFalse();
      expect(acceptsVideoProgressChange(SliderChangeMode.End, true, true)).assertTrue();
      expect(acceptsVideoProgressChange(SliderChangeMode.Click, false, true)).assertTrue();
      expect(acceptsVideoProgressChange(SliderChangeMode.Begin, true, false)).assertFalse();
      expect(videoProgressCommittedPosition(90, 15, true)).assertEqual(15);
      expect(videoProgressCommittedPosition(90, 15, false)).assertEqual(90);
    });
  });

  describe('VideoFullscreenSession', () => {
    it('starts_inline_and_enters_with_position_and_playback_intent', 0, (): void => {
      const state: VideoFullscreenSession = new VideoFullscreenSession();
      expect(state.controlsEnabled()).assertTrue();
      state.enter(23, true);
      expect(state.phase).assertEqual(VideoFullscreenPhase.ENTERING);
      expect(state.viewSession).assertEqual(state.session);
      expect(state.startTimeSeconds).assertEqual(23);
      expect(state.shouldResume).assertTrue();
      expect(state.controlsEnabled()).assertFalse();
    });
    it('activates_once_for_cover_then_prepare_or_prepare_then_cover', 0, (): void => {
      const state: VideoFullscreenSession = new VideoFullscreenSession();
      state.enter(5, false);
      state.coverAppeared = true;
      expect(state.activate(state.session)).assertFalse();
      state.videoPrepared = true;
      expect(state.activate(state.session)).assertTrue();
      expect(state.activate(state.session)).assertFalse();
      expect(state.controlsEnabled()).assertTrue();
      state.beginExit(); state.captureExit(6, false); state.completeExit();
      state.enter(7, false);
      state.videoPrepared = true;
      expect(state.activate(state.session)).assertFalse();
      state.coverAppeared = true;
      expect(state.activate(state.session)).assertTrue();
    });
    it('exit_before_activation_uses_entry_intent_and_returns_position_once', 0, (): void => {
      const state: VideoFullscreenSession = new VideoFullscreenSession();
      state.enter(9, true);
      expect(state.beginExit()).assertTrue();
      state.captureExit(11, false);
      expect(state.beginExit()).assertFalse();
      expect(state.startTimeSeconds).assertEqual(11);
      state.completeExit();
      expect(state.takeInlineResume()).assertTrue();
      expect(state.takeInlineResume()).assertFalse();
      expect(state.controlsEnabled()).assertTrue();
    });
    it('active_exit_uses_latest_pause_intent_and_clears_prepared_flags', 0, (): void => {
      const state: VideoFullscreenSession = new VideoFullscreenSession();
      state.enter(8, true);
      state.coverAppeared = true; state.videoPrepared = true;
      state.activate(state.session);
      state.beginExit(); state.captureExit(12, false); state.completeExit();
      expect(state.takeInlineResume()).assertFalse();
      expect(state.shouldResume).assertFalse();
      expect(state.videoPrepared).assertFalse();
      expect(state.coverAppeared).assertFalse();
      expect(state.transferApplied).assertFalse();
    });
    it('active_exit_can_resume_after_a_paused_entry', 0, (): void => {
      const state: VideoFullscreenSession = new VideoFullscreenSession();
      state.enter(8, false);
      state.coverAppeared = true; state.videoPrepared = true;
      state.activate(state.session);
      state.beginExit(); state.captureExit(13, true); state.completeExit();
      expect(state.takeInlineResume()).assertTrue();
    });
    it('rapid_reentry_rejects_previous_session_and_does_not_reuse_ready_flags', 0, (): void => {
      const state: VideoFullscreenSession = new VideoFullscreenSession();
      state.enter(8, true);
      const old: number = state.session;
      state.coverAppeared = true; state.videoPrepared = true; state.activate(old);
      state.beginExit(); state.captureExit(9, true); state.completeExit(); state.takeInlineResume();
      state.enter(9, false);
      expect(state.accepts(old)).assertFalse();
      expect(state.activate(old)).assertFalse();
      expect(state.active(old)).assertFalse();
      expect(state.activate(state.session)).assertFalse();
      expect(state.shouldResume).assertFalse();
    });
    it('accepts_failures_during_entry_and_active_but_rejects_exit_and_old_sessions', 0, (): void => {
      const state: VideoFullscreenSession = new VideoFullscreenSession();
      expect(state.acceptsFailure(state.session)).assertFalse();
      state.enter(12, false);
      const session: number = state.session;
      expect(state.acceptsFailure(session)).assertTrue();
      expect(state.acceptsFailure(session - 1)).assertFalse();
      state.coverAppeared = true; state.videoPrepared = true; state.activate(session);
      expect(state.acceptsFailure(session)).assertTrue();
      state.beginExit();
      expect(state.acceptsFailure(session)).assertFalse();
      state.dispose();
      expect(state.acceptsFailure(session)).assertFalse();
    });
    it('retry_rearms_preparation_without_reusing_ready_flags_or_entry_autoplay', 0, (): void => {
      const state: VideoFullscreenSession = new VideoFullscreenSession();
      state.enter(12, true);
      const session: number = state.session;
      state.coverAppeared = true; state.videoPrepared = true; state.activate(session);
      expect(state.prepareRetry(session, 19)).assertTrue();
      expect(state.phase).assertEqual(VideoFullscreenPhase.ENTERING);
      expect(state.startTimeSeconds).assertEqual(19);
      expect(state.shouldResume).assertFalse();
      expect(state.coverAppeared).assertTrue();
      expect(state.videoPrepared).assertFalse();
      expect(state.transferApplied).assertFalse();
      expect(state.activate(session)).assertFalse();
      state.videoPrepared = true;
      expect(state.activate(session)).assertTrue();
      expect(state.activate(session)).assertFalse();
    });
    it('entry_retry_preserves_cover_wait_and_rejects_stale_or_disposed_requests', 0, (): void => {
      const state: VideoFullscreenSession = new VideoFullscreenSession();
      state.enter(7, false);
      const session: number = state.session;
      expect(state.prepareRetry(session - 1, 99)).assertFalse();
      expect(state.startTimeSeconds).assertEqual(7);
      expect(state.prepareRetry(session, 7)).assertTrue();
      state.videoPrepared = true;
      expect(state.activate(session)).assertFalse();
      state.coverAppeared = true;
      expect(state.activate(session)).assertTrue();
      state.beginExit();
      expect(state.prepareRetry(session, 99)).assertFalse();
      state.dispose();
      expect(state.prepareRetry(session, 99)).assertFalse();
    });
    it('exit_invalidates_cover_and_prepared_callbacks_before_disappearance_completes', 0, (): void => {
      const state: VideoFullscreenSession = new VideoFullscreenSession();
      state.enter(8, true);
      const exiting: number = state.session;
      expect(state.accepts(exiting)).assertTrue();
      state.beginExit();
      expect(state.phase).assertEqual(VideoFullscreenPhase.EXITING);
      expect(state.accepts(exiting)).assertFalse();
      expect(state.activate(exiting)).assertFalse();
      state.captureExit(8, false);
      state.completeExit();
      state.enter(8, false);
      expect(state.accepts(exiting)).assertFalse();
      expect(state.accepts(state.session)).assertTrue();
    });
    it('dispose_invalidates_callbacks_and_appear_only_restores_inline_phase', 0, (): void => {
      const state: VideoFullscreenSession = new VideoFullscreenSession();
      state.enter(8, true);
      const old: number = state.session;
      state.dispose();
      expect(state.accepts(old)).assertFalse();
      expect(state.controlsEnabled()).assertFalse();
      expect(state.beginExit()).assertFalse();
      state.appear();
      expect(state.phase).assertEqual(VideoFullscreenPhase.INLINE);
      expect(state.accepts(old)).assertFalse();
      expect(state.beginExit()).assertFalse();
    });
  });

  describe('VideoProgressBinding', () => {
    it('uses_identity_after_initialization_and_calls_bound_before_promise_returns', 0, async (): Promise<void> => {
      const disk: BindingDeferredDisk = new BindingDeferredDisk();
      const service: VideoProgressService = new VideoProgressService(disk);
      const binding: VideoProgressBinding = new VideoProgressBinding(service);
      let id: string = 'before';
      let applied: number = 0;
      const pending: Promise<VideoProgressBindOutcome> = binding.load((): VideoProgressStorage => disk,
        (): VideoProgressIdentity => bindingTestIdentity(id), (): boolean => true,
        (_outcome: VideoProgressBindOutcome): void => { applied++; });
      id = 'after'; disk.finish();
      expect(await pending).assertEqual(VideoProgressBindOutcome.BOUND);
      expect(applied).assertEqual(1);
      expect(binding.key).assertEqual(service.bind(bindingTestIdentity('after')));
      binding.release(); await service.flush();
    });
    it('release_during_initialization_rejects_late_binding', 0, async (): Promise<void> => {
      const disk: BindingDeferredDisk = new BindingDeferredDisk();
      const service: VideoProgressService = new VideoProgressService(disk);
      const binding: VideoProgressBinding = new VideoProgressBinding(service);
      const pending: Promise<VideoProgressBindOutcome> = bindTestProgress(binding, disk);
      binding.release(); disk.finish();
      expect(await pending).assertEqual(VideoProgressBindOutcome.STALE);
      expect(binding.key).assertEqual('');
      expect(binding.owner).assertEqual(0);
    });
    it('newer_load_wins_and_initialization_is_shared', 0, async (): Promise<void> => {
      const disk: BindingDeferredDisk = new BindingDeferredDisk();
      const service: VideoProgressService = new VideoProgressService(disk);
      const binding: VideoProgressBinding = new VideoProgressBinding(service);
      const old: Promise<VideoProgressBindOutcome> = bindTestProgress(binding, disk, 'old');
      const latest: Promise<VideoProgressBindOutcome> = bindTestProgress(binding, disk, 'new');
      disk.finish();
      expect(await old).assertEqual(VideoProgressBindOutcome.STALE);
      expect(await latest).assertEqual(VideoProgressBindOutcome.BOUND);
      expect(disk.loads).assertEqual(1);
      expect(binding.key).assertEqual(service.bind(bindingTestIdentity('new')));
    });
    it('inactive_component_does_not_bind_or_call_restoration', 0, async (): Promise<void> => {
      const disk: BindingTestDisk = new BindingTestDisk();
      const service: VideoProgressService = new VideoProgressService(disk);
      const binding: VideoProgressBinding = new VideoProgressBinding(service);
      let applied: boolean = false;
      const result: VideoProgressBindOutcome = await binding.load((): VideoProgressStorage => disk,
        (): VideoProgressIdentity => bindingTestIdentity(), (): boolean => false,
        (_outcome: VideoProgressBindOutcome): void => { applied = true; });
      expect(result).assertEqual(VideoProgressBindOutcome.STALE);
      expect(applied).assertFalse();
      expect(binding.key).assertEqual('');
    });
    it('metadata_rebind_keeps_matching_writer_and_different_media_releases_it', 0, async (): Promise<void> => {
      const disk: BindingTestDisk = new BindingTestDisk();
      const service: VideoProgressService = new VideoProgressService(disk);
      const binding: VideoProgressBinding = new VideoProgressBinding(service);
      await bindTestProgress(binding, disk);
      binding.owner = service.begin(binding.key);
      const owner: number = binding.owner;
      service.update(owner, 19, 100);
      expect(await bindTestProgress(binding, disk)).assertEqual(VideoProgressBindOutcome.UNCHANGED);
      expect(binding.owner).assertEqual(owner);
      expect(await bindTestProgress(binding, disk, 'video-b')).assertEqual(VideoProgressBindOutcome.RELEASED_OWNER);
      expect(binding.owner).assertEqual(0);
      expect(service.owns(owner)).assertFalse();
      await service.flush();
    });
    it('account_switch_invalidates_previous_writer_and_rebinds_new_scope', 0, async (): Promise<void> => {
      const disk: BindingTestDisk = new BindingTestDisk();
      const service: VideoProgressService = new VideoProgressService(disk);
      const binding: VideoProgressBinding = new VideoProgressBinding(service);
      service.setAccount('a'); await bindTestProgress(binding, disk);
      binding.owner = service.begin(binding.key); binding.save(20, 100, true);
      const oldKey: string = binding.key;
      service.setAccount('b'); await bindTestProgress(binding, disk);
      expect(binding.account).assertEqual('b');
      expect(binding.key === oldKey).assertFalse();
      binding.save(80, 100, true);
      expect(service.read(binding.key).position).assertEqual(0);
      binding.release(); await service.flush();
    });
    it('restore_match_cancels_timeout_but_out_of_range_callback_does_not', 0, (): void => {
      const timer: RestoreTestScheduler = new RestoreTestScheduler();
      const binding: VideoProgressBinding = new VideoProgressBinding(new VideoProgressService(), timer);
      let seeks: number = 0; let timeouts: number = 0;
      binding.seek(20, 0, (): void => { seeks++; }, (): void => { timeouts++; });
      expect(seeks).assertEqual(1);
      expect(timer.lastDelay).assertEqual(VideoProgressConstants.SEEK_TIMEOUT_MS);
      expect(binding.matchesRestore(0)).assertFalse();
      expect(binding.matchesRestore(21)).assertTrue();
      binding.completeRestore(); timer.run(timer.latest);
      expect(timer.pending()).assertEqual(0);
      expect(binding.restoreTarget).assertEqual(-1);
      expect(timeouts).assertEqual(0);
    });
    it('timeout_keeps_restore_barrier_and_prevents_stale_progress_overwrite', 0, async (): Promise<void> => {
      const disk: BindingTestDisk = new BindingTestDisk();
      const service: VideoProgressService = new VideoProgressService(disk);
      const timer: RestoreTestScheduler = new RestoreTestScheduler();
      const binding: VideoProgressBinding = new VideoProgressBinding(service, timer);
      await bindTestProgress(binding, disk); binding.owner = service.begin(binding.key);
      binding.save(20, 100, true);
      let timeouts: number = 0;
      binding.seek(20, 0, (): void => {}, (): void => { timeouts++; });
      timer.run(timer.latest); binding.save(0, 100, true);
      expect(timeouts).assertEqual(1);
      expect(binding.restoreTarget).assertEqual(20);
      expect(service.read(binding.key).position).assertEqual(20);
      binding.completeRestore(); binding.save(22, 100, true);
      expect(service.read(binding.key).position).assertEqual(22);
      binding.release(); await service.flush();
    });
    it('new_seek_cancels_previous_timer_and_release_cleans_latest_timer', 0, (): void => {
      const timer: RestoreTestScheduler = new RestoreTestScheduler();
      const binding: VideoProgressBinding = new VideoProgressBinding(new VideoProgressService(), timer);
      let timeouts: number = 0;
      binding.seek(20, 0, (): void => {}, (): void => { timeouts++; });
      const old: number = timer.latest;
      binding.seek(30, 0, (): void => {}, (): void => { timeouts++; });
      expect(timer.pending()).assertEqual(1);
      timer.run(old); expect(timeouts).assertEqual(0);
      binding.release(); timer.run(timer.latest);
      expect(timeouts).assertEqual(0);
      expect(timer.pending()).assertEqual(0);
      expect(binding.restoreTarget).assertEqual(-1);
    });
    it('nearby_native_position_or_synchronous_seek_callback_needs_no_timer', 0, (): void => {
      const timer: RestoreTestScheduler = new RestoreTestScheduler();
      const binding: VideoProgressBinding = new VideoProgressBinding(new VideoProgressService(), timer);
      let seeks: number = 0;
      binding.seek(20, 20.01, (): void => { seeks++; }, (): void => {});
      expect(timer.pending()).assertEqual(0);
      binding.seek(30, 0, (): void => { binding.completeRestore(); seeks++; }, (): void => {});
      expect(timer.pending()).assertEqual(0);
      expect(seeks).assertEqual(2);
    });
    it('late_restore_after_switching_media_cannot_overwrite_either_video_or_release_new_writer', 0, async (): Promise<void> => {
      const disk: BindingTestDisk = new BindingTestDisk();
      const service: VideoProgressService = new VideoProgressService(disk);
      const timer: RestoreTestScheduler = new RestoreTestScheduler();
      const first: VideoProgressBinding = new VideoProgressBinding(service, timer);
      const second: VideoProgressBinding = new VideoProgressBinding(service);
      await bindTestProgress(first, disk, 'video-a');
      await bindTestProgress(second, disk, 'video-b');
      first.owner = service.begin(first.key); first.save(8, 100, true);
      let timeouts: number = 0;
      first.seek(8, 0, (): void => {}, (): void => { timeouts++; });
      second.owner = service.begin(second.key); second.save(21, 90, true);
      // A queued old seek acknowledgement arrives after B has taken playback ownership.
      first.completeRestore(); first.save(0, 100, true); first.release();
      timer.run(timer.latest);
      expect(timeouts).assertEqual(0);
      expect(timer.pending()).assertEqual(0);
      expect(service.read(first.key).position).assertEqual(8);
      expect(service.read(second.key).position).assertEqual(21);
      expect(service.owns(second.owner)).assertTrue();
      second.release(); await service.flush();
    });
    it('writer_handoff_prevents_previous_binding_from_saving_or_releasing_new_owner', 0, async (): Promise<void> => {
      const disk: BindingTestDisk = new BindingTestDisk();
      const service: VideoProgressService = new VideoProgressService(disk);
      const first: VideoProgressBinding = new VideoProgressBinding(service);
      const second: VideoProgressBinding = new VideoProgressBinding(service);
      await bindTestProgress(first, disk); await bindTestProgress(second, disk);
      first.owner = service.begin(first.key); first.save(10, 100, true);
      second.owner = service.begin(second.key); second.save(25, 100, true);
      first.save(0, 100, true); first.release();
      expect(service.owns(second.owner)).assertTrue();
      expect(service.read(second.key).position).assertEqual(25);
      second.release(); await service.flush();
    });
  });
}
