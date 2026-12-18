import { describe, it, expect } from '@ohos/hypium';
import { http } from '@kit.NetworkKit';
import { WeiboParser } from '../../../main/ets/service/WeiboParser';
import { WeiboJson } from '../../../main/ets/service/WeiboJson';
import { WeiboDirectMessageParser } from '../../../main/ets/service/WeiboDirectMessageParser';
import { WeiboNotificationParser } from '../../../main/ets/service/WeiboNotificationParser';
import { NotificationKind } from '../../../main/ets/model/NotificationModels';
import { MediaUrlPolicy } from '../../../main/ets/service/MediaUrlPolicy';
import { SecureMediaClient, SecureMediaResponse, SecureMediaTransport } from '../../../main/ets/service/SecureMediaTransport';
import { RateLimitPolicy } from '../../../main/ets/service/RateLimitPolicy';
import { AdaptiveLayoutMetrics } from '../../../main/ets/service/AdaptiveLayoutMetrics';
import { WeiboRepository } from '../../../main/ets/service/WeiboRepository';
import { WeiboHttpClient } from '../../../main/ets/service/WeiboHttpClient';
import { WeiboSession } from '../../../main/ets/service/WeiboSession';
import { ApiFailureKind, Result, WeiboPost } from '../../../main/ets/model/WeiboModels';

interface P2JsonFixture { id: string; count: number; text: string; }
class P2MediaClient extends SecureMediaClient {
  readonly urls: string[] = [];
  readonly cookies: string[] = [];
  readonly responses: SecureMediaResponse[] = [];
  async fetch(url: string, _method: http.RequestMethod, cookie: string, _limit: number): Promise<SecureMediaResponse> {
    this.urls.push(url); this.cookies.push(cookie);
    return this.responses.shift() ?? new SecureMediaResponse(404);
  }
}

class P2MissingProfileClient extends WeiboHttpClient {
  reads: number = 0;
  async get(_url: string, _referer: string = ''): Promise<Result<string>> {
    this.reads++; return Result.ok<string>('{"data":{}}');
  }
}

export default function p2DataSafetyTest(): void {
  describe('P2DataSafety', (): void => {
    it('rejects_missing_detail_and_profile_ids_at_success_boundaries', 0, async (): Promise<void> => {
      let postRejected: boolean = false;
      try { WeiboParser.parsePost('{}'); } catch (error) { postRejected = true; }
      expect(postRejected).assertTrue();
      const client: P2MissingProfileClient = new P2MissingProfileClient();
      const profile = await new WeiboRepository(client).profile('requested');
      expect(profile.success).assertFalse(); expect(profile.failureKind).assertEqual(ApiFailureKind.PARSE);
      expect(client.reads).assertEqual(1);
    });
    it('preserves_large_post_user_comment_and_pagination_ids_before_numeric_parsing', 0, (): void => {
      const post: WeiboPost = WeiboParser.parsePost('{"id":9007199254740993,"user":{"id":9007199254740995}}');
      expect(post.id).assertEqual('9007199254740993');
      expect(post.user.id).assertEqual('9007199254740995');
      const comments = WeiboParser.parseComments('{"data":{"data":[{"id":9007199254740997,"text":"ok"}],"max_id":9007199254740999}}');
      expect(comments.items[0].id).assertEqual('9007199254740997');
      expect(comments.nextCursor).assertEqual('9007199254740999');
    });
    it('preserves_large_notification_and_direct_message_ids', 0, (): void => {
      const notifications = WeiboNotificationParser.parsePage('{"data":{"data":[{"id":9007199254740993,"user":{"id":12},"status":{"id":9007199254740995}}]}}', NotificationKind.COMMENT, 1);
      expect(notifications.items[0].targetPostId).assertEqual('9007199254740995');
      const messages = WeiboDirectMessageParser.parseMessages('{"direct_messages":[{"id":9007199254740997,"text":"hello","sender_id":9007199254740999}]}', 'recipient');
      expect(messages.items[0].id).assertEqual('9007199254740997');
      expect(messages.items[0].senderId).assertEqual('9007199254740999');
    });
    it('does_not_rewrite_id_like_text_or_non_id_numeric_counts', 0, (): void => {
      const fixture: P2JsonFixture = { id: '9007199254740993', count: 12.5, text: 'quoted "id":9007199254740993' };
      const parsed: P2JsonFixture = WeiboJson.parse<P2JsonFixture>(JSON.stringify(fixture));
      expect(parsed.count).assertEqual(12.5);
      expect(parsed.text).assertEqual('quoted "id":9007199254740993');
      expect(WeiboJson.id(9007199254740992)).assertEqual('');
      expect(WeiboJson.id('1.5')).assertEqual('');
    });
    it('bounds_reposts_and_nested_comments_without_overflow', 0, (): void => {
      let raw: string = '{"idstr":"leaf"}';
      for (let depth: number = 0; depth < 20; depth++) { raw = '{"idstr":"p","retweeted_status":' + raw + '}'; }
      let post: WeiboPost | undefined = WeiboParser.parsePost(raw);
      let count: number = 0;
      while (post !== undefined) { count++; post = post.repost; }
      expect(count <= 9).assertTrue();
      let replies: string = '{"idstr":"leaf"}';
      for (let depth: number = 0; depth < 18; depth++) { replies = '{"idstr":"c","comments":[' + replies + ']}'; }
      const comments = WeiboParser.parseComments('{"data":{"data":[' + replies + ']}}');
      expect(comments.items.length).assertEqual(1);
    });
    it('rejects_excessively_nested_json_before_recursive_adapters', 0, (): void => {
      let raw: string = '{}';
      for (let depth: number = 0; depth < 80; depth++) { raw = '{"data":' + raw + '}'; }
      let rejected: boolean = false;
      try { WeiboParser.parsePost(raw); } catch (error) { rejected = true; }
      expect(rejected).assertTrue();
    });
    it('filters_insecure_media_and_chooses_a_secure_video_fallback', 0, (): void => {
      const post: WeiboPost = WeiboParser.parsePost('{"idstr":"p","pics":[{"url":"http://example.com/a"},{"url":"https://example.com/b"}],"page_info":{"media_info":{"mp4_720p_mp4":"http://example.com/unsafe","stream_url":"https://example.com/safe"}}}');
      expect(post.media.imageUrls.length).assertEqual(1);
      expect(post.media.videoUrl).assertEqual('https://example.com/safe');
      expect(MediaUrlPolicy.https('https://user:secret@weibo.cn/image')).assertEqual('');
      expect(MediaUrlPolicy.credentialUrl('https://weibo.cn.evil.example/image')).assertEqual('');
      expect(MediaUrlPolicy.credentialUrl('https://weibo.cn:444/image')).assertEqual('');
    });
    it('re_evaluates_credentials_for_each_secure_redirect', 0, async (): Promise<void> => {
      const client: P2MediaClient = new P2MediaClient();
      client.responses.push(new SecureMediaResponse(302, undefined, 'https://cdn.example.com/image'));
      client.responses.push(new SecureMediaResponse(200, new ArrayBuffer(3)));
      const transport: SecureMediaTransport = new SecureMediaTransport(client, async (_url: string): Promise<string> => 'synthetic-cookie');
      const bytes: ArrayBuffer | undefined = await transport.download('https://m.weibo.cn/image', 1024);
      expect(bytes?.byteLength).assertEqual(3);
      expect(client.cookies[0]).assertEqual('synthetic-cookie');
      expect(client.cookies[1]).assertEqual('');
    });
    it('public_media_redirects_cross_session_changes_without_resolving_cookies', 0, async (): Promise<void> => {
      let cookieCalls: number = 0;
      const transport: SecureMediaTransport = new SecureMediaTransport(new P2MediaClient(),
        async (_url: string): Promise<string> => { cookieCalls++; return 'synthetic-cookie'; });
      const urls: string[] = [];
      const response: SecureMediaResponse | undefined = await transport.followPublic('https://h5.sinaimg.cn/directory',
        async (target: string): Promise<SecureMediaResponse> => {
          urls.push(target);
          WeiboSession.invalidateRequests();
          return urls.length === 1 ? new SecureMediaResponse(302, undefined, 'https://m.weibo.cn/directory') :
            new SecureMediaResponse(200, new ArrayBuffer(3));
        });
      expect(response?.bytes?.byteLength).assertEqual(3);
      expect(urls[1]).assertEqual('https://m.weibo.cn/directory');
      expect(cookieCalls).assertEqual(0);
    });
    it('session_bound_media_stops_at_a_session_change_before_redirecting', 0, async (): Promise<void> => {
      let cookieCalls: number = 0;
      let requestCalls: number = 0;
      const transport: SecureMediaTransport = new SecureMediaTransport(new P2MediaClient(),
        async (_url: string): Promise<string> => { cookieCalls++; return 'synthetic-cookie'; });
      const response: SecureMediaResponse | undefined = await transport.follow('https://m.weibo.cn/image',
        async (_target: string, cookie: string): Promise<SecureMediaResponse> => {
          requestCalls++;
          expect(cookie).assertEqual('synthetic-cookie');
          WeiboSession.invalidateRequests();
          return new SecureMediaResponse(302, undefined, '/another-image');
        });
      expect(response === undefined).assertTrue();
      expect(cookieCalls).assertEqual(1);
      expect(requestCalls).assertEqual(1);
    });
    it('rejects_redirect_downgrades_and_loops_before_another_request', 0, async (): Promise<void> => {
      const client: P2MediaClient = new P2MediaClient();
      client.responses.push(new SecureMediaResponse(302, undefined, 'http://example.com/image'));
      const transport: SecureMediaTransport = new SecureMediaTransport(client);
      expect(await transport.download('https://cdn.example.com/image', 1024) === undefined).assertTrue();
      expect(client.urls.length).assertEqual(1);
      client.responses.push(new SecureMediaResponse(302, undefined, '/image'));
      expect(await transport.download('https://cdn.example.com/image', 1024) === undefined).assertTrue();
      expect(client.urls.length).assertEqual(2);
    });
    it('stream_redirects_follow_the_actual_get_without_a_head_precondition', 0, async (): Promise<void> => {
      const client: P2MediaClient = new P2MediaClient();
      const transport: SecureMediaTransport = new SecureMediaTransport(client);
      const urls: string[] = [];
      const result: SecureMediaResponse | undefined = await transport.follow('https://cdn.example.com/get-only',
        async (target: string, _cookie: string): Promise<SecureMediaResponse> => {
          urls.push(target);
          return urls.length === 1 ? new SecureMediaResponse(302, undefined, '/final') : new SecureMediaResponse(200);
        });
      expect(result?.status).assertEqual(200);
      expect(urls.length).assertEqual(2);
      expect(client.urls.length).assertEqual(0);
    });
    it('invalid_list_ids_are_not_emitted_as_comment_or_user_items', 0, (): void => {
      const comments = WeiboParser.parseComments('{"data":{"data":[{"text":"missing"},{"id":1.5},{"idstr":"valid"}]}}');
      expect(comments.items.length).assertEqual(1); expect(comments.items[0].id).assertEqual('valid');
      const users = WeiboParser.parseUsers('{"data":{"users":[{}, {"idstr":"valid"}]}}', 1);
      expect(users.items.length).assertEqual(1);
    });
    it('reads_case_insensitive_redirect_and_retry_headers', 0, (): void => {
      const headers: Record<string, string> = { 'rEtRy-AfTeR': '120', 'Location': 'https://example.com/a?b=1&c=2' };
      expect(MediaUrlPolicy.header(headers, 'retry-after')).assertEqual('120');
      expect(MediaUrlPolicy.header(headers, 'location')).assertEqual('https://example.com/a?b=1&c=2');
    });
    it('recognizes_limit_signals_and_respects_retry_after_without_extending_on_reads', 0, (): void => {
      const policy: RateLimitPolicy = new RateLimitPolicy();
      expect(policy.observe(429, '', '120', 1000)).assertEqual(120000);
      expect(policy.remaining(2000)).assertEqual(119000);
      expect(policy.remaining(121000)).assertEqual(0);
      expect(RateLimitPolicy.isLimited(200, '操作太频繁，请稍后再试')).assertTrue();
      expect(RateLimitPolicy.isLimited(403, '登录失效')).assertFalse();
      expect(RateLimitPolicy.retryAfterMs('invalid', 0)).assertEqual(60000);
      expect(RateLimitPolicy.retryAfterMs('Thu, 01 Jan 1970 00:02:00 GMT', 0)).assertEqual(120000);
    });
    it('invalid_entities_do_not_stop_a_full_raw_page_from_continuing', 0, (): void => {
      const rows: string[] = [];
      for (let index: number = 0; index < 19; index++) { rows.push('{"idstr":"u' + index.toString() + '"}'); }
      rows.push('{}');
      const page = WeiboParser.parseUsers('{"users":[' + rows.join(',') + ']}', 1);
      expect(page.items.length).assertEqual(19); expect(page.hasMore).assertTrue();
      const comments = WeiboParser.parseBasicComments('{"data":[{}]}', 1);
      expect(comments.items.length).assertEqual(0); expect(comments.hasMore).assertTrue();
    });
    it('uses_resource_inputs_for_attachment_grid_rows_and_gaps', 0, (): void => {
      expect(AdaptiveLayoutMetrics.attachmentGridHeight(0, 3, 96, 4)).assertEqual(0);
      expect(AdaptiveLayoutMetrics.attachmentGridHeight(4, 3, 96, 4)).assertEqual(196);
      expect(AdaptiveLayoutMetrics.attachmentGridHeight(9, 3, 100, 8)).assertEqual(316);
    });
  });
}
