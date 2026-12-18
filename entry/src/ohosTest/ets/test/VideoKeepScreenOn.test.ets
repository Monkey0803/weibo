import { describe, expect, it } from '@ohos/hypium';
import { AppVisibility } from '../../../main/ets/service/AppVisibility';
import { VideoKeepScreenOn, VideoScreenTarget } from '../../../main/ets/service/VideoKeepScreenOn';

class TestScreen implements VideoScreenTarget {
  keep: boolean = false;
  writes: boolean[] = [];
  failures: number = 0;
  pending?: Promise<void>;

  read(): boolean { return this.keep; }

  async write(keep: boolean): Promise<void> {
    this.writes.push(keep);
    if (this.failures > 0) {
      this.failures--;
      throw new Error('window unavailable');
    }
    if (this.pending) { await this.pending; }
    this.keep = keep;
  }
}

export default function videoKeepScreenOnTest(): void {
  describe('VideoKeepScreenOn', (): void => {
    it('pause_finish_and_error_release_only_the_current_player', 0, async (): Promise<void> => {
      const screen = new TestScreen();
      const service = new VideoKeepScreenOn(new AppVisibility());
      service.attach(screen);
      const first = service.acquire();
      await service.sync();
      expect(screen.keep).assertTrue();
      const second = service.acquire();
      await service.release(first);
      await service.sync();
      expect(screen.writes.length).assertEqual(1);
      await service.release(second);
      expect(screen.keep).assertFalse();
      await service.release(second);
      expect(screen.writes.length).assertEqual(2);
    });

    it('background_restores_and_foreground_requires_an_active_owner', 0, async (): Promise<void> => {
      const visibility = new AppVisibility();
      const screen = new TestScreen();
      const service = new VideoKeepScreenOn(visibility);
      service.attach(screen);
      const owner = service.acquire();
      await service.sync();
      visibility.foreground = false;
      await service.sync();
      expect(screen.keep).assertFalse();
      visibility.foreground = true;
      await service.sync();
      expect(screen.keep).assertTrue();
      visibility.foreground = false;
      await service.sync();
      await service.release(owner);
      visibility.foreground = true;
      await service.sync();
      expect(screen.keep).assertFalse();
    });

    it('preserves_an_existing_keep_screen_on_setting', 0, async (): Promise<void> => {
      const screen = new TestScreen();
      screen.keep = true;
      const service = new VideoKeepScreenOn(new AppVisibility());
      service.attach(screen);
      const owner = service.acquire();
      await service.sync();
      await service.release(owner);
      expect(screen.writes.length).assertEqual(0);
      expect(screen.keep).assertTrue();
    });

    it('late_enable_is_undone_after_detach_without_touching_new_window', 0, async (): Promise<void> => {
      const screen = new TestScreen();
      const service = new VideoKeepScreenOn(new AppVisibility());
      service.attach(screen);
      await service.sync();
      let finish: () => void = (): void => {};
      screen.pending = new Promise<void>((resolve: () => void): void => { finish = resolve; });
      const first = service.acquire();
      await Promise.resolve();
      expect(screen.writes.length).assertEqual(1);
      const detached = service.detach();
      const next = new TestScreen();
      service.attach(next);
      service.acquire();
      await service.sync();
      finish();
      await detached;
      await service.release(first);
      expect(screen.keep).assertFalse();
      expect(next.keep).assertTrue();
    });

    it('late_restore_cannot_override_new_playback', 0, async (): Promise<void> => {
      const screen = new TestScreen();
      const service = new VideoKeepScreenOn(new AppVisibility());
      service.attach(screen);
      const owner = service.acquire();
      await service.sync();
      let finish: () => void = (): void => {};
      screen.pending = new Promise<void>((resolve: () => void): void => { finish = resolve; });
      const restored = service.release(owner);
      await Promise.resolve();
      expect(screen.writes.length).assertEqual(2);
      service.acquire();
      finish();
      await restored;
      await service.sync();
      expect(screen.keep).assertTrue();
      expect(screen.writes.length).assertEqual(3);
    });

    it('retries_transient_restore_failure_and_keeps_queue_usable', 0, async (): Promise<void> => {
      const screen = new TestScreen();
      const service = new VideoKeepScreenOn(new AppVisibility());
      service.attach(screen);
      const owner = service.acquire();
      await service.sync();
      screen.failures = 1;
      await service.release(owner);
      expect(screen.keep).assertFalse();
      expect(screen.writes.length).assertEqual(3);
      service.acquire();
      await service.sync();
      expect(screen.keep).assertTrue();
    });
  });
}
