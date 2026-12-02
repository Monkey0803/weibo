import { describe, it, expect } from '@ohos/hypium';
import { AnimatedImageService } from '../../../main/ets/service/AnimatedImageService';

export default function animatedPreviewSessionTest(): void {
  describe('AnimatedPreviewSession', (): void => {
    it('preview_waits_for_inline_owner_release_and_resumes_only_after_last_owner', 0, async (): Promise<void> => {
      const service = new AnimatedImageService();
      let finish: () => void = (): void => {};
      let calls: number = 0;
      const unregister = service.registerInlineStop((): Promise<void> => {
        calls++; return new Promise<void>((resolve): void => { finish = resolve; });
      });
      const first = service.beginPreview();
      expect(service.previewActive).assertTrue(); expect(calls).assertEqual(1);
      finish(); await first.ready; unregister();
      const second = service.beginPreview(); await second.ready;
      first.release(); first.release(); expect(service.previewActive).assertTrue();
      second.release(); expect(service.previewActive).assertFalse(); expect(calls).assertEqual(1);
    });
    it('one_failed_inline_stop_does_not_prevent_preview_or_other_owner_cleanup', 0, async (): Promise<void> => {
      const service = new AnimatedImageService(); let calls: number = 0;
      service.registerInlineStop(async (): Promise<void> => { throw new Error('detached'); });
      service.registerInlineStop(async (): Promise<void> => { calls++; });
      const session = service.beginPreview(); await session.ready;
      expect(calls).assertEqual(1); session.release(); expect(service.previewActive).assertFalse();
    });
    it('preview_ready_waits_for_cancelled_native_work_to_finish', 0, async (): Promise<void> => {
      let finish: () => void = (): void => {};
      const service = new AnimatedImageService(() => new Promise<undefined>((resolve): void => {
        finish = (): void => resolve(undefined);
      }));
      const request = service.request('https://example.com/inflight.gif', 100, 4096);
      const session = service.beginPreview(); let ready: boolean = false;
      session.ready.then((): void => { ready = true; });
      for (let index: number = 0; index < 12; index++) { await Promise.resolve(); }
      expect(ready).assertFalse();
      finish(); await session.ready; expect(ready).assertTrue();
      expect(await request.promise).assertUndefined(); session.release();
    });
  });
}
