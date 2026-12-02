import { acceptsVideoProgressChange, videoProgressCommittedPosition } from '../../../main/ets/common/components/AppVideoPlayer';
import { accountManager } from '../../../main/ets/service/AccountManager';
import { AuthViewModel, AuthSessionRepository } from '../../../main/ets/viewmodel/AuthViewModel';
import { Result, SessionInfo, WeiboPost } from '../../../main/ets/model/WeiboModels';
import { WeiboParser } from '../../../main/ets/service/WeiboParser';
import { describe, expect, it } from '@ohos/hypium';
import { VideoProgressService, VideoProgressStorage, VideoProgressIdentity, VideoProgressRecord } from '../../../main/ets/service/VideoProgressService';

class MemoryProgressStorage implements VideoProgressStorage {
  value: string = '';
  writes: number = 0;
  async load(): Promise<string> { return this.value; }
  async save(value: string): Promise<void> { this.writes += 1; this.value = value; }
}

export default function videoProgressTest(): void {
  describe('VideoProgress', () => {
    it('shares_official_identity_across_urls_and_recovers_after_restart', 0, async (): Promise<void> => {
      const disk: MemoryProgressStorage = new MemoryProgressStorage();
      const service: VideoProgressService = new VideoProgressService(disk);
      await service.initialize();
      const first: string = service.bind(new VideoProgressIdentity('video-a', 'post-a', 'https://example.com/a?sign=1'));
      const owner: number = service.begin(first);
      service.update(owner, 19, 100);
      await service.flush();
      const restored: VideoProgressService = new VideoProgressService(disk);
      await restored.initialize();
      const second: string = restored.bind(new VideoProgressIdentity('video-a', 'post-b', 'https://example.com/b?sign=2'));
      expect(restored.read(second).position).assertEqual(19);
      expect(disk.value.includes('https://')).assertFalse();
    });
    it('promotes_url_and_post_aliases_to_official_identity', 0, async (): Promise<void> => {
      const service: VideoProgressService = new VideoProgressService(new MemoryProgressStorage());
      await service.initialize();
      const first: string = service.bind(new VideoProgressIdentity('', '', 'https://example.com/a?q=1'));
      service.update(service.begin(first), 13, 60);
      const second: string = service.bind(new VideoProgressIdentity('official', 'post', 'https://example.com/a?q=1'));
      expect(service.read(second).position).assertEqual(13);
      const third: string = service.bind(new VideoProgressIdentity('', 'post', 'https://example.com/new?q=2'));
      expect(service.read(third).position).assertEqual(13);
    });
    it('rejects_old_writers_and_accepts_backward_seeks', 0, async (): Promise<void> => {
      const service: VideoProgressService = new VideoProgressService(new MemoryProgressStorage());
      await service.initialize();
      const key: string = service.bind(new VideoProgressIdentity('v', '', ''));
      const old: number = service.begin(key);
      service.update(old, 40, 100);
      const current: number = service.begin(key);
      service.update(current, 8, 100);
      service.update(old, 41, 100);
      service.release(old);
      expect(service.owns(current)).assertTrue();
      expect(service.read(key).position).assertEqual(8);
    });
    it('isolates_accounts_and_deletes_removed_accounts', 0, async (): Promise<void> => {
      const service: VideoProgressService = new VideoProgressService(new MemoryProgressStorage());
      await service.initialize();
      service.setAccount('a');
      const identity: VideoProgressIdentity = new VideoProgressIdentity('v', '', '');
      const a: string = service.bind(identity);
      const old: number = service.begin(a);
      service.update(old, 20, 60);
      service.setAccount('b');
      service.update(old, 22, 60);
      const b: string = service.bind(identity);
      expect(service.read(b).position).assertEqual(0);
      service.setAccount('a');
      expect(service.read(service.bind(identity)).position).assertEqual(20);
      service.removeAccount('a');
      expect(service.read(service.bind(identity)).position).assertEqual(0);
    });
    it('marks_completion_and_resets_only_when_replayed', 0, async (): Promise<void> => {
      const service: VideoProgressService = new VideoProgressService(new MemoryProgressStorage());
      await service.initialize();
      const key: string = service.bind(new VideoProgressIdentity('v', '', ''));
      const owner: number = service.begin(key);
      service.update(owner, 60, 60, true);
      expect(service.read(key).completed).assertTrue();
      service.begin(key);
      expect(service.read(key).position).assertEqual(0);
      expect(service.read(key).completed).assertFalse();
    });
    it('rejects_invalid_values_and_resets_an_out_of_range_restore', 0, async (): Promise<void> => {
      const service: VideoProgressService = new VideoProgressService(new MemoryProgressStorage());
      await service.initialize();
      const key: string = service.bind(new VideoProgressIdentity('v', '', ''));
      const owner: number = service.begin(key);
      service.update(owner, 40, 60);
      service.update(owner, NaN, 60);
      service.update(owner, -2, 60);
      expect(service.read(key).position).assertEqual(40);
      expect(service.restorePosition(key, 30)).assertEqual(0);
    });
  });
}

class DelayedProgressStorage extends MemoryProgressStorage {
  loads: number = 0;
  concurrent: number = 0;
  maximum: number = 0;
  fail: boolean = false;
  failLoad: boolean = false;
  async load(): Promise<string> {
    this.loads += 1;
    if (this.failLoad) { throw new Error('read unavailable'); }
    await new Promise<void>((resolve: () => void): void => { setTimeout(resolve, 5); });
    return this.value;
  }
  async save(value: string): Promise<void> {
    this.concurrent += 1;
    this.maximum = Math.max(this.maximum, this.concurrent);
    await new Promise<void>((resolve: () => void): void => { setTimeout(resolve, 5); });
    this.concurrent -= 1;
    if (this.fail) { throw new Error('storage unavailable'); }
    await super.save(value);
  }
}

export function videoProgressStorageTest(): void {
  describe('VideoProgressStorage', () => {
    it('ignores_native_slider_clamping_without_user_input', 0, (): void => {
      expect(acceptsVideoProgressChange(SliderChangeMode.End, false, true)).assertFalse();
      expect(acceptsVideoProgressChange(SliderChangeMode.End, false, false)).assertFalse();
      expect(acceptsVideoProgressChange(SliderChangeMode.Click, true, false)).assertFalse();
      expect(acceptsVideoProgressChange(SliderChangeMode.Begin, true, true)).assertTrue();
      expect(acceptsVideoProgressChange(SliderChangeMode.Moving, true, true)).assertTrue();
      expect(acceptsVideoProgressChange(SliderChangeMode.End, true, true)).assertTrue();
      expect(acceptsVideoProgressChange(SliderChangeMode.Click, false, true)).assertTrue();
    });
    it('does_not_save_a_cancelled_drag_preview_when_leaving', 0, async (): Promise<void> => {
      const service: VideoProgressService = new VideoProgressService(new MemoryProgressStorage());
      await service.initialize();
      const key: string = service.bind(new VideoProgressIdentity('v', '', ''));
      const owner: number = service.begin(key);
      service.update(owner, 9, 60);
      const preview: number = 40;
      service.update(owner, videoProgressCommittedPosition(preview, 9, true), 60);
      service.release(owner);
      expect(service.read(key).position).assertEqual(9);
      expect(videoProgressCommittedPosition(preview, 9, false)).assertEqual(40);
      await service.flush();
    });
    it('does_not_broadcast_identical_identity_bindings', 0, async (): Promise<void> => {
      const service: VideoProgressService = new VideoProgressService(new MemoryProgressStorage());
      await service.initialize();
      const identity: VideoProgressIdentity = new VideoProgressIdentity('v', 'p', 'u');
      service.bind(identity);
      const revision: number = service.revision;
      service.bind(identity);
      expect(service.revision).assertEqual(revision);
      await service.flush();
    });
    it('initializes_once_and_does_not_bind_before_disk_load', 0, async (): Promise<void> => {
      const disk: DelayedProgressStorage = new DelayedProgressStorage();
      const service: VideoProgressService = new VideoProgressService(disk);
      const first: Promise<void> = service.initialize();
      const second: Promise<void> = service.initialize();
      expect(first === second).assertTrue();
      expect(service.bind(new VideoProgressIdentity('v', '', ''))).assertEqual('');
      await first;
      expect(disk.loads).assertEqual(1);
    });
    it('serializes_flushes_and_keeps_the_latest_snapshot', 0, async (): Promise<void> => {
      const disk: DelayedProgressStorage = new DelayedProgressStorage();
      const service: VideoProgressService = new VideoProgressService(disk);
      await service.initialize();
      const key: string = service.bind(new VideoProgressIdentity('v', '', ''));
      const owner: number = service.begin(key);
      service.update(owner, 12, 60);
      const first: Promise<void> = service.flush();
      await Promise.resolve();
      service.update(owner, 18, 60);
      const second: Promise<void> = service.flush();
      await first;
      await second;
      expect(disk.maximum).assertEqual(1);
      const restored: VideoProgressService = new VideoProgressService(disk);
      await restored.initialize();
      expect(restored.read(restored.bind(new VideoProgressIdentity('v', '', ''))).position).assertEqual(18);
      await restored.flush();
    });
    it('does_not_overwrite_existing_disk_history_after_an_initial_read_failure', 0, async (): Promise<void> => {
      const disk: DelayedProgressStorage = new DelayedProgressStorage();
      const identity: VideoProgressIdentity = new VideoProgressIdentity('v', '', '');
      const previous: VideoProgressService = new VideoProgressService(disk);
      await previous.initialize();
      const oldKey: string = previous.bind(identity);
      previous.update(previous.begin(oldKey), 9, 60);
      await previous.flush();
      const saved: string = disk.value;
      disk.failLoad = true;
      const unavailable: VideoProgressService = new VideoProgressService(disk);
      await unavailable.initialize();
      const key: string = unavailable.bind(identity);
      unavailable.update(unavailable.begin(key), 17, 60);
      await unavailable.flush();
      expect(unavailable.read(key).position).assertEqual(17);
      expect(disk.value).assertEqual(saved);
      disk.failLoad = false;
      const restored: VideoProgressService = new VideoProgressService(disk);
      await restored.initialize();
      expect(restored.read(restored.bind(identity)).position).assertEqual(9);
      await restored.flush();
    });
    it('retains_memory_on_failure_and_can_retry', 0, async (): Promise<void> => {
      const disk: DelayedProgressStorage = new DelayedProgressStorage();
      const service: VideoProgressService = new VideoProgressService(disk);
      await service.initialize();
      const key: string = service.bind(new VideoProgressIdentity('v', '', ''));
      service.update(service.begin(key), 9, 60);
      disk.fail = true;
      await service.flush();
      expect(service.read(key).position).assertEqual(9);
      disk.fail = false;
      await service.flush();
      expect(disk.writes).assertEqual(1);
    });
    it('rejects_corrupt_payloads_without_blocking_playback', 0, async (): Promise<void> => {
      const disk: MemoryProgressStorage = new MemoryProgressStorage();
      disk.value = '{"version":1,"records":[null,{"position":-9}]}';
      const service: VideoProgressService = new VideoProgressService(disk);
      await service.initialize();
      const key: string = service.bind(new VideoProgressIdentity('v', '', ''));
      expect(service.read(key).position).assertEqual(0);
      service.update(service.begin(key), 3, 60);
      await service.flush();
    });
    it('does_not_merge_distinct_official_ids_or_arbitrary_url_queries', 0, async (): Promise<void> => {
      const service: VideoProgressService = new VideoProgressService(new MemoryProgressStorage());
      await service.initialize();
      const a: string = service.bind(new VideoProgressIdentity('a', 'p', 'https://example.com/v?x=1'));
      service.update(service.begin(a), 9, 60);
      const b: string = service.bind(new VideoProgressIdentity('b', 'p', 'https://example.com/v?x=1'));
      expect(service.read(b).position).assertEqual(0);
      const c: string = service.bind(new VideoProgressIdentity('', '', 'https://example.com/v?x=2'));
      expect(service.read(c).position).assertEqual(0);
      await service.flush();
    });
    it('keeps_existing_bindings_when_alias_records_merge', 0, async (): Promise<void> => {
      const service: VideoProgressService = new VideoProgressService(new MemoryProgressStorage());
      await service.initialize();
      const old: string = service.bind(new VideoProgressIdentity('', 'p', ''));
      service.update(service.begin(old), 8, 60);
      const official: string = service.bind(new VideoProgressIdentity('v', '', 'u'));
      service.update(service.begin(official), 17, 60);
      const combined: string = service.bind(new VideoProgressIdentity('v', 'p', 'u'));
      expect(service.read(old).position).assertEqual(17);
      expect(service.read(combined).position).assertEqual(17);
      await service.flush();
    });
    it('preserves_stable_aliases_after_many_signed_url_changes', 0, async (): Promise<void> => {
      const service: VideoProgressService = new VideoProgressService(new MemoryProgressStorage());
      await service.initialize();
      const original: string = service.bind(new VideoProgressIdentity('official', 'p', 'old'));
      service.update(service.begin(original), 17, 60);
      for (let i: number = 0; i < 12; i += 1) {
        service.bind(new VideoProgressIdentity('', 'p', 'new-' + i.toString()));
      }
      const otherPost: string = service.bind(new VideoProgressIdentity('official', 'other-post', 'different'));
      expect(service.read(otherPost).position).assertEqual(17);
      await service.flush();
    });
    it('compresses_redirects_after_multiple_merges', 0, async (): Promise<void> => {
      const service: VideoProgressService = new VideoProgressService(new MemoryProgressStorage());
      await service.initialize();
      const a: string = service.bind(new VideoProgressIdentity('', 'p', ''));
      service.update(service.begin(a), 4, 60);
      const b: string = service.bind(new VideoProgressIdentity('v', '', 'u'));
      service.update(service.begin(b), 8, 60);
      service.bind(new VideoProgressIdentity('v', 'p', 'u'));
      const c: string = service.bind(new VideoProgressIdentity('', '', 'third'));
      service.update(service.begin(c), 16, 60);
      service.bind(new VideoProgressIdentity('v', '', 'third'));
      expect(service.read(a).position).assertEqual(16);
      expect(service.read(b).position).assertEqual(16);
      service.update(service.begin(a), 19, 60);
      expect(service.read(c).position).assertEqual(19);
      await service.flush();
    });
    it('uses_the_original_reposted_video_identity', 0, (): void => {
      const post: WeiboPost = WeiboParser.parsePost('{"idstr":"outer","retweeted_status":' +
        '{"idstr":"original","page_info":{"object_id":"1034:video","media_info":{"stream_url":"https://example.com/v"}}}}');
      expect(post.repost?.media.videoId).assertEqual('1034:video');
      expect(post.repost?.media.videoPostId).assertEqual('original');
    });
    it('invalidates_a_writer_before_an_account_transition_finishes', 0, async (): Promise<void> => {
      const service: VideoProgressService = new VideoProgressService(new MemoryProgressStorage());
      await service.initialize();
      service.setAccount('a');
      const key: string = service.bind(new VideoProgressIdentity('v', '', ''));
      const old: number = service.begin(key);
      service.update(old, 9, 60);
      const revision: number = service.revision;
      service.invalidateWriter();
      expect(service.revision > revision).assertTrue();
      service.update(old, 0, 60);
      expect(service.read(key).position).assertEqual(9);
      const next: number = service.begin(key);
      service.release(old);
      expect(service.owns(next)).assertTrue();
      await service.flush();
    });
    it('moves_expired_authenticated_sessions_to_guest_history', 0, async (): Promise<void> => {
      const service: VideoProgressService = new VideoProgressService(new MemoryProgressStorage());
      await service.initialize();
      service.setAccount('previous');
      const vm: AuthViewModel = new AuthViewModel(accountManager, new GuestProgressSessionRepository(false), service);
      await vm.refresh();
      expect(service.accountId()).assertEqual('');
      service.setAccount('previous');
      const failed: AuthViewModel = new AuthViewModel(accountManager, new GuestProgressSessionRepository(true), service);
      await failed.refresh();
      expect(service.accountId()).assertEqual('');
    });
    it('bounds_capacity_and_expires_old_records', 0, async (): Promise<void> => {
      const disk: MemoryProgressStorage = new MemoryProgressStorage();
      const service: VideoProgressService = new VideoProgressService(disk);
      await service.initialize();
      for (let i: number = 0; i < VideoProgressService.MAX_RECORDS + 2; i += 1) {
        const key: string = service.bind(new VideoProgressIdentity('video-' + i.toString(), '', ''));
        service.update(service.begin(key), 5, 60);
      }
      await service.flush();
      const payload: ProgressTestPayload = JSON.parse(disk.value) as ProgressTestPayload;
      expect(payload.records.length).assertEqual(VideoProgressService.MAX_RECORDS);
      payload.records.forEach((record: VideoProgressRecord): void => { record.updatedAt = Date.now() - VideoProgressService.RETENTION_MS - 1; });
      disk.value = JSON.stringify(payload);
      const restored: VideoProgressService = new VideoProgressService(disk);
      await restored.initialize();
      const key: string = restored.bind(new VideoProgressIdentity('video-501', '', ''));
      expect(restored.read(key).position).assertEqual(0);
      await restored.flush();
    });
  });
}

interface ProgressTestPayload {
  version: number;
  records: VideoProgressRecord[];
}

class GuestProgressSessionRepository implements AuthSessionRepository {
  private expired: boolean;
  constructor(expired: boolean) { this.expired = expired; }
  async session(): Promise<Result<SessionInfo>> {
    return this.expired ? Result.fail<SessionInfo>('expired', true) : Result.ok<SessionInfo>(new SessionInfo(false));
  }
}
