import { describe, expect, it } from '@ohos/hypium';
import { ApiFailureKind, CommentLoadMode, FeedKind, PageResult, WeiboPost, Result, SearchKind, SessionSnapshot, WeiboComment } from '../../../main/ets/model/WeiboModels';
import { NotificationKind } from '../../../main/ets/model/NotificationModels';
import { accountManager } from '../../../main/ets/service/AccountManager';
import { WeiboHttpClient } from '../../../main/ets/service/WeiboHttpClient';
import { WeiboRepository } from '../../../main/ets/service/WeiboRepository';
import { WeiboSessionRepository } from '../../../main/ets/service/WeiboSessionRepository';
import { WeiboRepositoryContext } from '../../../main/ets/service/WeiboRepositoryContext';
import { WeiboPublishRepository, WeiboUploadPreparation } from '../../../main/ets/service/WeiboPublishRepository';
import { ComposePreparedUploadImage } from '../../../main/ets/service/ComposeImageUploadService';
import { PostInteractionStore } from '../../../main/ets/service/PostInteractionStore';
import { WriteOperationGuard } from '../../../main/ets/service/WriteOperationGuard';
import { WeiboSession } from '../../../main/ets/service/WeiboSession';
import { TestPendingResult, TestResultQueue } from './TestResultQueue';

class RepositoryCall {
  readonly method: string;
  readonly url: string;
  readonly body: string;
  readonly referer: string;
  constructor(method: string, url: string, body: string, referer: string) {
    this.method = method; this.url = url; this.body = body; this.referer = referer;
  }
}
class RepositoryCompositionClient extends WeiboHttpClient {
  readonly calls: RepositoryCall[] = [];
  readonly reads: TestResultQueue<string> = new TestResultQueue<string>();
  readonly writes: TestResultQueue<string> = new TestResultQueue<string>();
  async get(url: string, referer: string = ''): Promise<Result<string>> {
    this.calls.push(new RepositoryCall('GET', url, '', referer)); return await this.reads.next();
  }
  async post(url: string, body: string, referer: string = ''): Promise<Result<string>> {
    this.calls.push(new RepositoryCall('POST', url, body, referer)); return await this.writes.next();
  }
  async postMobilePicture(_bytes: ArrayBuffer, fileName: string, contentType: string): Promise<Result<string>> {
    this.calls.push(new RepositoryCall('MOBILE_PICTURE', '', fileName, contentType)); return await this.writes.next();
  }
  async postDesktopPicture(_bytes: ArrayBuffer, contentType: string): Promise<Result<string>> {
    this.calls.push(new RepositoryCall('DESKTOP_PICTURE', '', '', contentType)); return await this.writes.next();
  }
}
class RepositoryFixture {
  readonly client: RepositoryCompositionClient = new RepositoryCompositionClient();
  readonly guard: WriteOperationGuard = new WriteOperationGuard();
  readonly store: PostInteractionStore = new PostInteractionStore();
  readonly repository: WeiboRepository = new WeiboRepository(this.client, this.guard, this.store);
  refreshCalls: number = 0;
  readonly sessionRepository: WeiboSessionRepository = new WeiboSessionRepository(
    new WeiboRepositoryContext(this.client, this.guard, this.store), async (): Promise<SessionSnapshot> => {
      this.refreshCalls += 1; return new SessionSnapshot(false);
    });
}
class RepositoryUploadPreparation implements WeiboUploadPreparation {
  pending: TestPendingResult<ComposePreparedUploadImage> | undefined = undefined;
  contentType: string = 'image/jpeg';
  fail: boolean = false;
  async prepare(_path: string, _name: string): Promise<ComposePreparedUploadImage> {
    if (this.fail) { throw new Error('fixture preparation failure'); }
    if (this.pending !== undefined) {
      const response: Result<ComposePreparedUploadImage> = await this.pending.response;
      if (response.data !== undefined) { return response.data; }
      throw new Error('fixture missing image');
    }
    return new ComposePreparedUploadImage(new ArrayBuffer(4), 'prepared.jpg', this.contentType);
  }
}
class RepositoryCommentOverride extends WeiboRepository {
  async createCommentDetail(_id: string, _text: string): Promise<Result<WeiboComment>> {
    const comment: WeiboComment = new WeiboComment(); comment.id = 'override'; return Result.ok<WeiboComment>(comment);
  }
}
function repositoryPostJson(id: string = '90071992547409931234'): string {
  return '{"data":{"idstr":"' + id + '","text":"short","attitudes_count":3,"liked":false}}';
}
function repositoryPublisher(f: RepositoryFixture, upload: RepositoryUploadPreparation): WeiboPublishRepository {
  return new WeiboPublishRepository(new WeiboRepositoryContext(f.client, f.guard, f.store), upload);
}

export default function weiboRepositoryCompositionTest(): void {
  describe('WeiboRepositoryComposition', (): void => {
    it('coalesces_inflight_list_reads_only_for_the_same_context', 0, async (): Promise<void> => {
      const f = new RepositoryFixture();
      const pending = f.client.reads.defer();
      f.client.reads.enqueue(Result.ok<string>('second'));
      f.client.reads.enqueue(Result.ok<string>('fresh'));
      const first = f.client.sharedList('list', 'a');
      const shared = f.client.sharedList('list', 'a');
      expect((await f.client.sharedList('list', 'b')).data).assertEqual('second');
      expect(f.client.calls.length).assertEqual(2);
      pending.finish(Result.fail<string>('offline', false, ApiFailureKind.NETWORK));
      expect((await first).failureKind).assertEqual(ApiFailureKind.NETWORK);
      expect((await shared).failureKind).assertEqual(ApiFailureKind.NETWORK);
      expect((await f.client.sharedList('list', 'a')).data).assertEqual('fresh');
    });
    it('favorites_keeps_unavailable_rows_out_of_shared_interaction_state', 0, async (): Promise<void> => {
      const previous: string = accountManager.activeUserId;
      accountManager.activeUserId = 'favorites-fixture';
      try {
        const f: RepositoryFixture = new RepositoryFixture();
        f.client.reads.enqueue(Result.ok<string>('{"data":[{"id":"1","user":{"id":"12"}},{"id":"2","deleted":"1","pics":{}}]}'));
        const page: Result<PageResult<WeiboPost>> = await f.repository.favorites('favorites-fixture', 1);
        expect(page.success).assertTrue(); expect(page.data?.items.length).assertEqual(2);
        expect(page.data?.items[0].interactionState !== undefined).assertTrue();
        expect(page.data?.items[1].unavailable).assertTrue();
        expect(page.data?.items[1].interactionState === undefined).assertTrue();
      } finally { accountManager.activeUserId = previous; }
    });
    it('verification_reads_keep_auth_and_cooldown_metadata_and_do_not_close_unknown_writes', 0, async (): Promise<void> => {
      const kinds: ApiFailureKind[] = [ApiFailureKind.AUTH_EXPIRED, ApiFailureKind.RATE_LIMITED];
      for (let index: number = 0; index < kinds.length; index++) {
        const kind: ApiFailureKind = kinds[index];
        const auth: boolean = kind === ApiFailureKind.AUTH_EXPIRED;
        const f: RepositoryFixture = new RepositoryFixture();
        for (let i: number = 0; i < 8; i++) { f.client.writes.enqueue(Result.fail<string>('', false, ApiFailureKind.NETWORK)); }
        const pending = [await f.repository.publish('audit'), await f.repository.repost('p', 'p', 'audit'),
          await f.repository.createCommentDetail('p', 'audit'), await f.repository.sendDirectMessage('peer', 'self', 'audit'),
          await f.repository.follow('u', false), await f.repository.like('p', false),
          await f.repository.favorite('p', false), await f.repository.deletePost('p', 'p')];
        for (let i: number = 0; i < pending.length; i++) {
          expect(pending[i].failureKind).assertEqual(ApiFailureKind.RESULT_UNKNOWN);
          f.client.reads.enqueue(Result.fail<string>('audit verification', auth, kind, auth ? 401 : 429, '', auth ? 0 : 1234));
          const result = await f.repository.verifyWrite(pending[i].writeKey);
          expect(result.success).assertFalse();
          expect(result.failureKind).assertEqual(kind);
          expect(result.authRequired).assertEqual(auth);
          expect(result.statusCode).assertEqual(auth ? 401 : 429);
          expect(result.retryAfterMs).assertEqual(auth ? 0 : 1234);
          expect(f.guard.operation(pending[i].writeKey) !== undefined).assertTrue();
        }
      }
    });

    it('both_upload_formats_preserve_rejection_metadata', 0, async (): Promise<void> => {
      const f: RepositoryFixture = new RepositoryFixture();
      const preparation: RepositoryUploadPreparation = new RepositoryUploadPreparation();
      const publisher: WeiboPublishRepository = repositoryPublisher(f, preparation);
      const formats: string[] = ['image/png', 'image/gif'];
      for (let index: number = 0; index < formats.length; index++) {
        preparation.contentType = formats[index];
        f.client.writes.enqueue(Result.fail<string>('cooldown', false, ApiFailureKind.RATE_LIMITED, 429, '', 1234));
        const result = await publisher.uploadPicture('/synthetic', 'synthetic.png', formats[index]);
        expect(result.success).assertFalse();
        expect(result.failureKind).assertEqual(ApiFailureKind.RATE_LIMITED);
        expect(result.retryAfterMs).assertEqual(1234);
      }
    });

    it('mention_network_degradation_keeps_known_items_but_does_not_claim_an_unknown_empty_result', 0, async (): Promise<void> => {
      const f: RepositoryFixture = new RepositoryFixture();
      f.client.reads.enqueue(Result.ok<string>('{"data":{"list":[{"id":"known"}]}}'));
      f.client.reads.enqueue(Result.fail<string>('', false, ApiFailureKind.NETWORK));
      const partial = await f.repository.notifications(NotificationKind.MENTION, 1);
      expect(partial.success).assertTrue();
      expect(partial.data?.items[0].id).assertEqual('known');
      f.client.reads.enqueue(Result.ok<string>('{"data":{"list":[]}}'));
      f.client.reads.enqueue(Result.fail<string>('', false, ApiFailureKind.NETWORK));
      const unknown = await f.repository.notifications(NotificationKind.MENTION, 1);
      expect(unknown.success).assertFalse();
      expect(unknown.failureKind).assertEqual(ApiFailureKind.NETWORK);
    });

    it('restricted_read_statuses_stop_comment_and_notification_candidates', 0, async (): Promise<void> => {
      const statuses: number[] = [403, 432];
      for (let index: number = 0; index < statuses.length; index++) {
        const f: RepositoryFixture = new RepositoryFixture();
        for (let i: number = 0; i < 3; i++) {
          f.client.reads.enqueue(Result.fail<string>('restricted', false, ApiFailureKind.HTTP_STATUS, statuses[index]));
        }
        await f.repository.comments('p', '', '');
        await f.repository.notifications(NotificationKind.LIKE, 1);
        await f.repository.notifications(NotificationKind.MENTION, 1);
        expect(f.client.calls.length).assertEqual(3);
      }
    });

    it('all_read_entrypoints_preserve_authentication_and_rate_limit_failures', 0, async (): Promise<void> => {
      const previous: string = accountManager.activeUserId;
      accountManager.activeUserId = 'audit-account';
      try {
        const kinds: ApiFailureKind[] = [ApiFailureKind.AUTH_EXPIRED, ApiFailureKind.RATE_LIMITED];
        for (let index: number = 0; index < kinds.length; index++) {
          const kind: ApiFailureKind = kinds[index];
          const auth: boolean = kind === ApiFailureKind.AUTH_EXPIRED;
          const f: RepositoryFixture = new RepositoryFixture();
          for (let i: number = 0; i < 40; i++) {
            f.client.reads.enqueue(Result.fail<string>('audit failure', auth, kind, auth ? 401 : 429, '', auth ? 0 : 1234));
          }
          const results = [await f.sessionRepository.session(), await f.repository.feed(FeedKind.HOT, 1, ''),
            await f.repository.feed(FeedKind.FOLLOWING, 1, ''), await f.repository.search('audit', 1),
            await f.repository.searchUsers('audit', 1), await f.repository.postDetail('p', false),
            await f.repository.postInteractionSnapshot('p'), await f.repository.userPosts('u', 1),
            await f.repository.profile('u'), await f.repository.socialUsers('u', false, 1),
            await f.repository.socialUsers('u', true, 1), await f.repository.reposts('p', 1),
            await f.repository.favorites('audit-account', 1), await f.repository.hotTopics(),
            await f.repository.comments('p', '', ''), await f.repository.comments('p', '', 'basic:1'),
            await f.repository.commentReplies('p', 'c', ''),
            await f.repository.notifications(NotificationKind.COMMENT, 1),
            await f.repository.notifications(NotificationKind.MENTION, 1),
            await f.repository.notifications(NotificationKind.LIKE, 1),
            await f.repository.notificationUnreadCounts(), await f.repository.directMessageConversations(),
            await f.repository.directMessages('peer', 'self')];
          results.forEach((result): void => {
            expect(result.success).assertFalse();
            expect(result.failureKind).assertEqual(kind);
            expect(result.authRequired).assertEqual(auth);
            expect(result.statusCode).assertEqual(auth ? 401 : 429);
            expect(result.retryAfterMs).assertEqual(auth ? 0 : 1234);
          });
          expect(f.client.calls.length).assertEqual(results.length);
        }
      } finally { accountManager.activeUserId = previous; }
    });

    it('all_list_entrypoints_reject_missing_success_payloads', 0, async (): Promise<void> => {
      const previous: string = accountManager.activeUserId;
      accountManager.activeUserId = 'audit-account';
      try {
        const f: RepositoryFixture = new RepositoryFixture();
        for (let i: number = 0; i < 40; i++) { f.client.reads.enqueue(Result.ok<string>('{"ok":1,"data":{}}')); }
        const results = [await f.sessionRepository.session(), await f.repository.feed(FeedKind.HOT, 1, ''),
          await f.repository.feed(FeedKind.FOLLOWING, 1, ''), await f.repository.search('audit', 1),
          await f.repository.searchUsers('audit', 1), await f.repository.postDetail('p', false),
          await f.repository.profile('u'), await f.repository.userPosts('u', 1),
          await f.repository.socialUsers('u', false, 1), await f.repository.reposts('p', 1),
          await f.repository.favorites('audit-account', 1), await f.repository.hotTopics(),
          await f.repository.comments('p', '', 'hot:1'), await f.repository.comments('p', '', 'basic:1'),
          await f.repository.commentReplies('p', 'c', ''),
          await f.repository.notifications(NotificationKind.COMMENT, 1),
          await f.repository.notifications(NotificationKind.MENTION, 1),
          await f.repository.notifications(NotificationKind.LIKE, 1),
          await f.repository.notificationUnreadCounts(), await f.repository.directMessageConversations(),
          await f.repository.directMessages('peer', 'self')];
        results.forEach((result): void => {
          expect(result.success).assertFalse();
          expect(result.failureKind).assertEqual(ApiFailureKind.PARSE);
        });
      } finally { accountManager.activeUserId = previous; }
    });

    it('all_business_writes_preserve_explicit_rejection_without_network_side_effects', 0, async (): Promise<void> => {
      const kinds: ApiFailureKind[] = [ApiFailureKind.AUTH_EXPIRED, ApiFailureKind.RATE_LIMITED, ApiFailureKind.API_REJECTED];
      for (let index: number = 0; index < kinds.length; index++) {
        const f: RepositoryFixture = new RepositoryFixture();
        const kind: ApiFailureKind = kinds[index];
        const auth: boolean = kind === ApiFailureKind.AUTH_EXPIRED;
        for (let i: number = 0; i < 12; i++) { f.client.writes.enqueue(Result.fail<string>('audit failure', auth, kind)); }
        const results = [await f.repository.like('p', false), await f.repository.follow('u', false),
          await f.repository.favorite('p', false), await f.repository.deletePost('p', 'p'),
          await f.repository.repost('p', 'p', 'audit'), await f.repository.publish('audit'),
          await f.repository.createCommentDetail('p', 'audit'), await f.repository.createComment('p', 'audit'),
          await f.repository.sendDirectMessage('peer', 'self', 'audit')];
        results.forEach((result): void => {
          expect(result.success).assertFalse();
          expect(result.failureKind).assertEqual(kind);
          expect(result.authRequired).assertEqual(auth);
        });
        expect(f.client.calls.length).assertEqual(results.length);
      }
    });

    it('mention_secondary_auth_failure_is_not_hidden_by_a_successful_primary_page', 0, async (): Promise<void> => {
      const f: RepositoryFixture = new RepositoryFixture();
      f.client.reads.enqueue(Result.ok<string>('{"data":{"list":[]}}'));
      f.client.reads.enqueue(Result.fail<string>('login', true, ApiFailureKind.AUTH_EXPIRED));
      const result = await f.repository.notifications(NotificationKind.MENTION, 1);
      expect(result.success).assertFalse();
      expect(result.authRequired).assertTrue();
      expect(f.client.calls.length).assertEqual(2);
    });

    it('session_keeps_config_route_and_string_identity', 0, async (): Promise<void> => {
      const f: RepositoryFixture = new RepositoryFixture();
      f.client.reads.enqueue(Result.ok<string>('{"data":{"login":true,"uid":"90071992547409931234"}}'));
      const result = await f.sessionRepository.session();
      expect(result.data?.userId).assertEqual('90071992547409931234');
      expect(f.client.calls[0].url).assertEqual('https://m.weibo.cn/api/config');
      expect(f.refreshCalls).assertEqual(1);
    });
    it('post_lists_keep_independent_routes_cursors_and_search_kind', 0, async (): Promise<void> => {
      const f: RepositoryFixture = new RepositoryFixture();
      for (let i: number = 0; i < 6; i++) { f.client.reads.enqueue(Result.ok<string>('{"data":{"statuses":[]}}')); }
      await f.repository.feed(FeedKind.HOT, 3, 'a/b');
      await f.repository.feed(FeedKind.FOLLOWING, 9, 'next/1');
      await f.repository.search('a & b', 4, SearchKind.COMPREHENSIVE);
      await f.repository.userPosts('u/1', 2); await f.repository.reposts('p/1', 5); await f.repository.hotTopics();
      expect(f.client.calls[0].url).assertEqual('https://m.weibo.cn/api/container/getIndex?containerid=102803&openApp=0&page=3&since_id=a%2Fb');
      expect(f.client.calls[1].url.includes('next%2F1')).assertTrue();
      expect(f.client.calls[1].referer.length > 0).assertTrue();
      expect(f.client.calls[2].url.includes('a%20%26%20b')).assertTrue();
      expect(f.client.calls[3].url).assertEqual('https://m.weibo.cn/api/container/getIndex?type=uid&value=u%2F1&containerid=107603u%2F1&page=2');
      expect(f.client.calls[4].url).assertEqual('https://m.weibo.cn/api/statuses/repostTimeline?id=p%2F1&page=5&count=20');
      expect(f.client.calls[5].url).assertEqual('https://weibo.com/ajax/side/hotSearch');
    });
    it('detail_keeps_string_id_and_full_text_opt_out', 0, async (): Promise<void> => {
      const f: RepositoryFixture = new RepositoryFixture(); f.client.reads.enqueue(Result.ok<string>(repositoryPostJson()));
      const result = await f.repository.postDetail('p/1', false);
      expect(result.data?.id).assertEqual('90071992547409931234'); expect(f.client.calls.length).assertEqual(1);
      expect(f.client.calls[0].url).assertEqual('https://m.weibo.cn/api/statuses/show?id=p%2F1');
    });
    it('long_text_failure_still_uses_embedded_fallback', 0, async (): Promise<void> => {
      const f: RepositoryFixture = new RepositoryFixture();
      f.client.reads.enqueue(Result.ok<string>('{"data":{"idstr":"123","text":"short","isLongText":true,"longText":{"longTextContent":"embedded full"}}}'));
      f.client.reads.enqueue(Result.fail<string>('', false, ApiFailureKind.NETWORK));
      const result = await f.repository.postDetail('123');
      expect(result.success).assertTrue(); expect(result.data?.text).assertEqual('embedded full');
      expect(f.client.calls.length).assertEqual(2);
    });
    it('comment_first_page_falls_back_but_cursor_and_network_do_not', 0, async (): Promise<void> => {
      const f: RepositoryFixture = new RepositoryFixture();
      f.client.reads.enqueue(Result.ok<string>('bad json')); f.client.reads.enqueue(Result.ok<string>('{"data":[]}'));
      const fallback = await f.repository.comments('post', 'mid/1', '');
      expect(fallback.data?.mode).assertEqual(CommentLoadMode.BASIC);
      expect(f.client.calls[1].url).assertEqual('https://m.weibo.cn/api/comments/show?id=mid%2F1&page=1&count=20');
      f.client.reads.enqueue(Result.ok<string>('bad json')); await f.repository.comments('post', '', 'hot:next/1');
      expect(f.client.calls[2].url.includes('max_id=next%2F1')).assertTrue();
      f.client.reads.enqueue(Result.fail<string>('', false, ApiFailureKind.NETWORK)); await f.repository.comments('post', '', '');
      expect(f.client.calls.length).assertEqual(4);
    });
    it('basic_comment_cursor_and_reply_referer_stay_separate', 0, async (): Promise<void> => {
      const f: RepositoryFixture = new RepositoryFixture();
      f.client.reads.enqueue(Result.ok<string>('{"data":[{"idstr":"c1","text":"ok"}]}'));
      const result = await f.repository.comments('p', '', 'basic:2');
      expect(result.data?.nextCursor).assertEqual('basic:3');
      f.client.reads.enqueue(Result.ok<string>('{"data":{"data":[],"max_id_str":"7"}}'));
      const replies = await f.repository.commentReplies('p/1', 'c/1', 'r/1');
      expect(replies.data?.nextCursor).assertEqual('7');
      expect(f.client.calls[1].url).assertEqual('https://m.weibo.cn/comments/hotFlowChild?cid=c%2F1&max_id_type=0&max_id=r%2F1');
      expect(f.client.calls[1].referer.endsWith('?cid=c%2F1')).assertTrue();
    });
    it('hot_comment_cursor_round_trips_type_and_large_id', 0, async (): Promise<void> => {
      const f: RepositoryFixture = new RepositoryFixture();
      f.client.reads.enqueue(Result.ok<string>('{"data":{"data":[{"idstr":"c1"}],"max_id":90071992547409935555,"max_id_type":1}}'));
      const first = await f.repository.comments('p', '', '');
      f.client.reads.enqueue(Result.ok<string>('{"data":{"data":[],"max_id":0,"max_id_type":1}}'));
      const last = await f.repository.comments('p', '', first.data?.nextCursor ?? '');
      expect(f.client.calls[1].url).assertEqual('https://m.weibo.cn/comments/hotflow?id=p&mid=p&max_id_type=1&max_id=90071992547409935555');
      expect(last.data?.hasMore).assertFalse();
      expect(f.client.calls.length).assertEqual(2);
    });
    it('hot_feed_uses_cardlist_since_id_on_next_request', 0, async (): Promise<void> => {
      const f: RepositoryFixture = new RepositoryFixture();
      f.client.reads.enqueue(Result.ok<string>('{"data":{"cards":[{"mblog":{"idstr":"p"}}],"cardlistInfo":{"since_id":"next/large","total":30}}}'));
      const first = await f.repository.feed(FeedKind.HOT, 1, '');
      f.client.reads.enqueue(Result.ok<string>('{"data":{"cards":[{"mblog":{"idstr":"last"}}],"cardlistInfo":{"since_id":"0"}}}'));
      const last = await f.repository.feed(FeedKind.HOT, 2, first.data?.nextCursor ?? '');
      expect(f.client.calls[1].url).assertEqual('https://m.weibo.cn/api/container/getIndex?containerid=102803&openApp=0&page=2&since_id=next%2Flarge');
      expect(last.data?.hasMore).assertFalse();
    });
    it('numeric_zero_hot_cursor_ends_even_with_last_page_posts', 0, async (): Promise<void> => {
      const f: RepositoryFixture = new RepositoryFixture();
      f.client.reads.enqueue(Result.ok<string>('{"data":{"cards":[{"mblog":{"idstr":"last"}}],"cardlistInfo":{"since_id":0,"total":999}}}'));
      const last = await f.repository.feed(FeedKind.HOT, 2, '1');
      expect(last.data?.items.length).assertEqual(1);
      expect(last.data?.hasMore).assertFalse();
    });
    it('reply_cursor_keeps_server_type_and_direct_envelope', 0, async (): Promise<void> => {
      const f: RepositoryFixture = new RepositoryFixture();
      f.client.reads.enqueue(Result.ok<string>('{"data":[{"idstr":"r1"}],"max_id":"123","max_id_type":1}'));
      const first = await f.repository.commentReplies('p', 'c', '');
      expect(first.data?.items.length).assertEqual(1);
      expect(first.data?.nextCursor).assertEqual('reply:1:123');
      f.client.reads.enqueue(Result.ok<string>('{"data":[],"max_id":0}'));
      await f.repository.commentReplies('p', 'c', first.data?.nextCursor ?? '');
      expect(f.client.calls[1].url).assertEqual('https://m.weibo.cn/comments/hotFlowChild?cid=c&max_id_type=1&max_id=123');
    });
    it('profile_detail_failure_does_not_discard_summary_and_social_route_is_desktop', 0, async (): Promise<void> => {
      const f: RepositoryFixture = new RepositoryFixture();
      f.client.reads.enqueue(Result.ok<string>('{"data":{"userInfo":{"idstr":"123","screen_name":"fixture"}}}'));
      f.client.reads.enqueue(Result.fail<string>('', false, ApiFailureKind.NETWORK));
      expect((await f.repository.profile('123')).data?.name).assertEqual('fixture');
      f.client.reads.enqueue(Result.ok<string>('{"users":[]}')); await f.repository.socialUsers('u/1', true, 3);
      expect(f.client.calls[1].url).assertEqual('https://weibo.com/ajax/profile/detail?uid=123');
      expect(f.client.calls[2].url.includes('page=3')).assertTrue(); expect(f.client.calls[2].url.startsWith('https://weibo.com/')).assertTrue();
    });
    it('like_notifications_fallback_stops_on_auth_or_network', 0, async (): Promise<void> => {
      const f: RepositoryFixture = new RepositoryFixture();
      f.client.reads.enqueue(Result.fail<string>('', false, ApiFailureKind.API_REJECTED));
      f.client.reads.enqueue(Result.ok<string>('{"data":{"attitudes":[],"next_cursor":"99"}}'));
      const page = await f.repository.notifications(NotificationKind.LIKE, 2, 'a/b');
      expect(page.success).assertTrue(); expect(f.client.calls.length).assertEqual(2);
      expect(f.client.calls[1].url).assertEqual('https://weibo.com/ajax/message/like?count=20&max_id=a%2Fb');
      f.client.reads.enqueue(Result.fail<string>('login', true, ApiFailureKind.AUTH_EXPIRED));
      expect((await f.repository.notifications(NotificationKind.LIKE, 1)).authRequired).assertTrue();
      f.client.reads.enqueue(Result.fail<string>('', false, ApiFailureKind.NETWORK)); await f.repository.notifications(NotificationKind.LIKE, 1);
      expect(f.client.calls.length).assertEqual(4);
    });
    it('mentions_keep_primary_priority_and_secondary_success', 0, async (): Promise<void> => {
      const f: RepositoryFixture = new RepositoryFixture();
      f.client.reads.enqueue(Result.ok<string>('{"data":{"list":[{"id":"same","text":"primary"}],"next_cursor":"a"}}'));
      f.client.reads.enqueue(Result.ok<string>('{"data":{"list":[{"id":"same","text":"other"},{"id":"b"}],"next_cursor":"b"}}'));
      const page = await f.repository.notifications(NotificationKind.MENTION, 3);
      expect(page.data?.items.length).assertEqual(2); expect(page.data?.items[0].text).assertEqual('primary');
      expect(page.data?.nextCursor).assertEqual('a'); expect(page.data?.nextPage).assertEqual(4);
      f.client.reads.enqueue(Result.fail<string>('primary failed')); f.client.reads.enqueue(Result.ok<string>('{"data":{"list":[]}}'));
      expect((await f.repository.notifications(NotificationKind.MENTION, 1)).success).assertTrue();
    });
    it('direct_message_reads_preserve_peer_direction_and_cursor', 0, async (): Promise<void> => {
      const f: RepositoryFixture = new RepositoryFixture();
      f.client.reads.enqueue(Result.ok<string>('{"contacts":[],"next_cursor":"8"}'));
      expect((await f.repository.directMessageConversations('9')).data?.nextCursor).assertEqual('8');
      f.client.reads.enqueue(Result.ok<string>('{"direct_messages":[{"idstr":"7","text":"synthetic","sender_idstr":"self"}]}'));
      const messages = await f.repository.directMessages('peer/1', 'self', '6/1');
      expect(messages.success).assertTrue(); expect(f.client.calls[1].url.includes('peer%2F1')).assertTrue();
      expect(f.client.calls[1].url.includes('6%2F1')).assertTrue();
    });
    it('all_domains_preserve_read_failure_metadata', 0, async (): Promise<void> => {
      const f: RepositoryFixture = new RepositoryFixture();
      for (let i: number = 0; i < 7; i++) { f.client.reads.enqueue(Result.fail<string>('limited', false, ApiFailureKind.RATE_LIMITED, 429, '', 1234)); }
      const results = [await f.repository.feed(FeedKind.HOT, 1, ''), await f.repository.profile('p'),
        await f.repository.comments('p', '', 'hot:1'), await f.repository.notificationUnreadCounts(),
        await f.repository.directMessages('peer', 'self'), await f.repository.directMessageConversations(), await f.sessionRepository.session()];
      results.forEach((result): void => {
        expect(result.message).assertEqual('limited'); expect(result.failureKind).assertEqual(ApiFailureKind.RATE_LIMITED);
        expect(result.statusCode).assertEqual(429); expect(result.retryAfterMs).assertEqual(1234);
      });
    });
    it('all_domains_convert_malformed_success_to_parse_failure', 0, async (): Promise<void> => {
      const f: RepositoryFixture = new RepositoryFixture();
      for (let i: number = 0; i < 6; i++) { f.client.reads.enqueue(Result.ok<string>('bad json')); }
      const results = [await f.repository.postDetail('p', false), await f.repository.profile('p'),
        await f.repository.comments('p', '', 'hot:1'), await f.repository.notificationUnreadCounts(),
        await f.repository.directMessages('peer', 'self'), await f.sessionRepository.session()];
      results.forEach((result): void => { expect(result.failureKind).assertEqual(ApiFailureKind.PARSE); });
    });
    it('write_routes_keep_bodies_directions_and_server_receipts', 0, async (): Promise<void> => {
      const f: RepositoryFixture = new RepositoryFixture();
      for (let i: number = 0; i < 7; i++) { f.client.writes.enqueue(Result.ok<string>('{"ok":1}')); }
      expect((await f.repository.like('p/1', true)).success).assertTrue();
      expect((await f.repository.follow('u/1', true)).success).assertTrue();
      expect((await f.repository.favorite('p/1', false)).success).assertTrue();
      expect((await f.repository.deletePost('p/1', 'm/1')).success).assertTrue();
      expect((await f.repository.repost('p/1', 'm/1', 'a & b')).success).assertTrue();
      expect(f.client.calls[0].url.endsWith('/api/attitudes/destroy')).assertTrue();
      expect(f.client.calls[1].url).assertEqual('https://weibo.com/ajax/friendships/destory');
      expect(f.client.calls[1].body).assertEqual('uid=u%2F1');
      expect(f.client.calls[2].url.endsWith('/ajax/statuses/createFavorites')).assertTrue();
      expect(f.client.calls[4].body.includes('a%20%26%20b')).assertTrue();
    });
    it('comment_boolean_wrapper_keeps_subclass_dispatch', 0, async (): Promise<void> => {
      expect((await new RepositoryCommentOverride().createComment('p', 'text')).success).assertTrue();
    });
    it('created_comment_publish_and_message_parse_real_receipts', 0, async (): Promise<void> => {
      const f: RepositoryFixture = new RepositoryFixture();
      f.client.writes.enqueue(Result.ok<string>('{"data":{"idstr":"c1","text":"synthetic"}}'));
      expect((await f.repository.createCommentDetail('p', 'a & b')).data?.id).assertEqual('c1');
      f.client.writes.enqueue(Result.ok<string>('{"data":{"idstr":"p1","text":"synthetic"}}'));
      expect((await f.repository.publish('text', ['pic1'])).data?.id).assertEqual('p1');
      f.client.writes.enqueue(Result.ok<string>('{"direct_message":{"idstr":"m1","text":"synthetic","sender_idstr":"self"}}'));
      expect((await f.repository.sendDirectMessage('peer', 'self', 'synthetic')).data?.id).assertEqual('m1');
      expect(f.client.calls[0].body.includes('a%20%26%20b')).assertTrue();
      expect(f.client.calls[1].body.includes('pic1')).assertTrue();
    });
    it('missing_write_receipt_blocks_resending_instead_of_faking_success', 0, async (): Promise<void> => {
      const f: RepositoryFixture = new RepositoryFixture(); f.client.writes.enqueue(Result.ok<string>('{}'));
      const first = await f.repository.publish('text'); const second = await f.repository.publish('edited');
      expect(first.failureKind).assertEqual(ApiFailureKind.RESULT_UNKNOWN); expect(second.writeKey).assertEqual(first.writeKey);
      expect(f.client.calls.length).assertEqual(1);
    });
    it('shared_guard_blocks_duplicates_across_facades_and_keeps_domains_independent', 0, async (): Promise<void> => {
      const f: RepositoryFixture = new RepositoryFixture();
      const other: WeiboRepository = new WeiboRepository(f.client, f.guard, f.store);
      f.client.writes.enqueue(Result.fail<string>('', false, ApiFailureKind.NETWORK));
      const first = await f.repository.sendDirectMessage('peer', 'self', 'first');
      const repeated = await other.sendDirectMessage('peer', 'self', 'edited');
      expect(repeated.writeKey).assertEqual(first.writeKey); expect(f.client.calls.length).assertEqual(1);
      f.client.writes.enqueue(Result.ok<string>('{"ok":1}')); expect((await other.follow('peer', false)).success).assertTrue();
      expect(f.client.calls.length).assertEqual(2);
    });
    it('pending_write_is_not_sent_twice_and_late_account_response_is_invalid', 0, async (): Promise<void> => {
      const f: RepositoryFixture = new RepositoryFixture(); const pending = f.client.writes.defer();
      const first = f.repository.like('p', false); expect((await f.repository.like('p', false)).success).assertFalse();
      WeiboSession.invalidateRequests(); pending.finish(Result.ok<string>('{"ok":1}'));
      expect((await first).failureKind).assertEqual(ApiFailureKind.AUTH_EXPIRED); expect(f.client.calls.length).assertEqual(1);
    });
    it('verification_remains_read_only_and_rejects_late_session_changes', 0, async (): Promise<void> => {
      const f: RepositoryFixture = new RepositoryFixture(); f.client.writes.enqueue(Result.fail<string>('', false, ApiFailureKind.NETWORK));
      const unknown = await f.repository.like('p', false); const pending = f.client.reads.defer();
      const verify = f.repository.verifyWrite(unknown.writeKey); WeiboSession.invalidateRequests();
      pending.finish(Result.ok<string>(repositoryPostJson('p')));
      expect((await verify).failureKind).assertEqual(ApiFailureKind.AUTH_EXPIRED);
      expect(f.client.calls.filter((call: RepositoryCall): boolean => call.method === 'POST').length).assertEqual(1);
      expect(f.guard.operation(unknown.writeKey)?.accountId).assertEqual(accountManager.activeUserId);
    });
    it('verification_reuses_domain_reads_and_one_time_ticket', 0, async (): Promise<void> => {
      const f: RepositoryFixture = new RepositoryFixture(); f.client.writes.enqueue(Result.fail<string>('', false, ApiFailureKind.NETWORK));
      const unknown = await f.repository.follow('u', false);
      f.client.reads.enqueue(Result.ok<string>('{"data":{"userInfo":{"idstr":"u","screen_name":"fixture","following":true}}}'));
      f.client.reads.enqueue(Result.ok<string>('{"data":{}}'));
      const verified = await f.repository.verifyWrite(unknown.writeKey);
      expect(verified.success).assertTrue(); expect(verified.data?.following).assertTrue();
      expect(f.guard.confirmHandled(unknown.writeKey, verified.data?.verification ?? 0)).assertTrue();
      expect(f.guard.confirmHandled(unknown.writeKey, verified.data?.verification ?? 0)).assertFalse();
    });
    it('account_switch_rejects_pending_domain_write_and_wrong_account_verification', 0, async (): Promise<void> => {
      const f: RepositoryFixture = new RepositoryFixture(); const original: string = accountManager.activeUserId;
      f.client.writes.enqueue(Result.fail<string>('', false, ApiFailureKind.NETWORK));
      const unknown = await f.repository.like('uncertain-old-account', false);
      expect(f.guard.operation(unknown.writeKey) !== undefined).assertTrue();
      const pending = f.client.writes.defer(); const first = f.repository.follow('peer', false);
      try {
        accountManager.activeUserId = original + '-fixture-other';
        pending.finish(Result.ok<string>('{"ok":1}'));
        expect((await first).failureKind).assertEqual(ApiFailureKind.AUTH_EXPIRED);
        expect((await f.repository.verifyWrite(unknown.writeKey)).authRequired).assertTrue();
        expect(f.client.calls.length).assertEqual(2);
        expect(f.client.calls.filter((call: RepositoryCall): boolean => call.method === 'GET').length).assertEqual(0);
      } finally { accountManager.activeUserId = original; }
    });
    it('write_verification_routes_comment_message_and_publish_through_the_facade', 0, async (): Promise<void> => {
      const f: RepositoryFixture = new RepositoryFixture();
      for (let index: number = 0; index < 3; index++) { f.client.writes.enqueue(Result.fail<string>('', false, ApiFailureKind.NETWORK)); }
      const comment = await f.repository.createCommentDetail('p', 'synthetic');
      f.client.reads.enqueue(Result.ok<string>('{"data":{"data":[{"idstr":"c","text":"synthetic","user":{"screen_name":"fixture"}}]}}'));
      const commentRead = await f.repository.verifyWrite(comment.writeKey);
      expect(commentRead.data?.summary.includes('fixture: synthetic')).assertTrue();
      const message = await f.repository.sendDirectMessage('peer', 'self', 'synthetic');
      f.client.reads.enqueue(Result.ok<string>('{"direct_messages":[{"idstr":"m","text":"synthetic","sender_idstr":"self"}]}'));
      expect((await f.repository.verifyWrite(message.writeKey)).data?.summary.includes('synthetic')).assertTrue();
      const publish = await f.repository.publish('synthetic');
      f.client.reads.enqueue(Result.ok<string>('{"data":{"statuses":[{"idstr":"p","text":"synthetic"}]}}'));
      expect((await f.repository.verifyWrite(publish.writeKey)).data?.summary.includes('synthetic')).assertTrue();
      expect(f.client.calls.filter((call: RepositoryCall): boolean => call.method === 'POST').length).assertEqual(3);
    });
    it('empty_repost_rejection_is_only_normalized_for_the_known_server_message', 0, async (): Promise<void> => {
      const f: RepositoryFixture = new RepositoryFixture();
      f.client.reads.enqueue(Result.fail<string>('暂无转发', false, ApiFailureKind.API_REJECTED));
      expect((await f.repository.reposts('p', 1)).data?.items.length).assertEqual(0);
      f.client.reads.enqueue(Result.fail<string>('different rejection', false, ApiFailureKind.API_REJECTED));
      expect((await f.repository.reposts('p', 1)).failureKind).assertEqual(ApiFailureKind.API_REJECTED);
    });
    it('upload_uses_prepared_format_and_desktop_envelope_without_new_transport', 0, async (): Promise<void> => {
      const f: RepositoryFixture = new RepositoryFixture(); const upload: RepositoryUploadPreparation = new RepositoryUploadPreparation();
      const publisher: WeiboPublishRepository = repositoryPublisher(f, upload);
      f.client.writes.enqueue(Result.ok<string>('{"pic":{"pid":"mobile"}}'));
      expect((await publisher.uploadPicture('/fixture', 'raw.png', 'image/png')).data).assertEqual('mobile');
      expect(f.client.calls[0].method).assertEqual('MOBILE_PICTURE'); expect(f.client.calls[0].body).assertEqual('prepared.jpg');
      upload.contentType = 'image/gif'; f.client.writes.enqueue(Result.ok<string>('callback({"data":{"pics":{"pic_1":{"pid":"desktop"}}}})'));
      expect((await publisher.uploadPicture('/fixture', 'raw.png', 'image/png')).data).assertEqual('desktop');
      expect(f.client.calls[1].method).assertEqual('DESKTOP_PICTURE');
    });
    it('upload_preparation_failure_and_account_change_never_send_bytes', 0, async (): Promise<void> => {
      const f: RepositoryFixture = new RepositoryFixture(); const upload: RepositoryUploadPreparation = new RepositoryUploadPreparation();
      const publisher: WeiboPublishRepository = repositoryPublisher(f, upload); upload.fail = true;
      expect((await publisher.uploadPicture('/fixture', 'x', '')).failureKind).assertEqual(ApiFailureKind.PARSE);
      upload.fail = false; const pending: TestPendingResult<ComposePreparedUploadImage> = new TestPendingResult<ComposePreparedUploadImage>();
      upload.pending = pending; const result = publisher.uploadPicture('/fixture', 'x', ''); WeiboSession.invalidateRequests();
      pending.finish(Result.ok<ComposePreparedUploadImage>(new ComposePreparedUploadImage(new ArrayBuffer(4), 'x.jpg', 'image/jpeg')));
      expect((await result).failureKind).assertEqual(ApiFailureKind.AUTH_EXPIRED); expect(f.client.calls.length).assertEqual(0);
    });
  });
}
