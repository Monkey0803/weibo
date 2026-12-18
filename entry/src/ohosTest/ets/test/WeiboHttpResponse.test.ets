import { describe, expect, it } from '@ohos/hypium';
import { http } from '@kit.NetworkKit';
import { ApiFailureKind, FeedKind, LoadState, PageResult, Result, WeiboPost } from '../../../main/ets/model/WeiboModels';
import { WeiboHttpClient } from '../../../main/ets/service/WeiboHttpClient';
import { WeiboRepository } from '../../../main/ets/service/WeiboRepository';
import { FeedRepository, FeedViewModel } from '../../../main/ets/viewmodel/FeedViewModel';

class ResponseFixtureClient extends WeiboHttpClient {
  body: string = '{"ok":-100}';
  status: number = 200;

  classify(status: number, body: string): Result<string> {
    return this.contentResult(0, status, body);
  }

  uploadResponse(body: string): Result<string> {
    const response: http.HttpResponse = { result: body, resultType: http.HttpDataType.STRING,
      responseCode: 200, header: new Object(), cookies: '',
      performanceTiming: { dnsTiming: 0, tcpTiming: 0, tlsTiming: 0, firstSendTiming: 0,
        firstReceiveTiming: 0, totalFinishTiming: 0, redirectTiming: 0, responseHeaderTiming: 0,
        responseBodyTiming: 0, totalTiming: 0 } };
    return this.responseResult(0, response, 'https://picupload.weibo.com/interface/pic_upload.php');
  }

  async get(_url: string, _referer: string = ''): Promise<Result<string>> {
    return this.classify(this.status, this.body);
  }
}

class ResponseFeedRepository implements FeedRepository {
  private readonly repository: WeiboRepository;

  constructor(client: ResponseFixtureClient) {
    this.repository = new WeiboRepository(client);
  }

  feed(kind: FeedKind, page: number, cursor: string): Promise<Result<PageResult<WeiboPost>>> {
    return this.repository.feed(kind, page, cursor);
  }
}

export default function weiboHttpResponseTest(): void {
  describe('WeiboHttpResponse', (): void => {
    it('normalizes_numeric_string_codes_and_rejects_invalid_flags', 0, (): void => {
      const client: ResponseFixtureClient = new ResponseFixtureClient();
      expect(client.classify(200, '{"ok":"-100"}').success).assertFalse();
      expect(client.classify(200, '{"ok":"0","data":{"cards":[]}}').success).assertFalse();
      expect(client.classify(200, '{"ok":"1","data":{"cards":[]}}').success).assertTrue();
      expect(client.classify(200, '{"error_code":"21327"}').authRequired).assertTrue();
      expect(client.classify(200, '{"ok":false}').failureKind).assertEqual(ApiFailureKind.PARSE);
      expect(client.classify(200, '{"ok":null}').failureKind).assertEqual(ApiFailureKind.PARSE);
    });

    it('classifies_wrapped_upload_rejections_and_rate_limits_before_extracting_picture_ids', 0, (): void => {
      const client: ResponseFixtureClient = new ResponseFixtureClient();
      const refused = client.uploadResponse('callback({"ok":0,"msg":"请先登录","pic_id":"must-not-succeed"});');
      expect(refused.success).assertFalse();
      expect(refused.authRequired).assertTrue();
      const limited = client.uploadResponse('callback({"error_code":"10023"});');
      expect(limited.failureKind).assertEqual(ApiFailureKind.RATE_LIMITED);
      expect(limited.retryAfterMs > 0).assertTrue();
      const accepted = new ResponseFixtureClient().uploadResponse('callback({"pic_id":"synthetic"});');
      expect(accepted.success).assertTrue();
      expect(accepted.data).assertEqual('{"pic_id":"synthetic"}');
    });

    it('keeps_rejection_when_the_server_message_is_not_a_string', 0, (): void => {
      const client: ResponseFixtureClient = new ResponseFixtureClient();
      const result = client.classify(200, '{"ok":-100,"msg":{"unexpected":true}}');
      expect(result.success).assertFalse();
      expect(result.failureKind).assertEqual(ApiFailureKind.API_REJECTED);
      expect(client.classify(200, '{"error_code":21301}').authRequired).assertTrue();
      expect(client.classify(200, '{"error_code":21327}').authRequired).assertTrue();
    });

    it('rejects_negative_ok_without_claiming_it_is_an_empty_success', 0, (): void => {
      const client: ResponseFixtureClient = new ResponseFixtureClient();
      const result: Result<string> = client.classify(200, '{"ok":-100}');
      expect(result.success).assertFalse();
      expect(result.authRequired).assertFalse();
      expect(result.failureKind).assertEqual(ApiFailureKind.API_REJECTED);
    });

    it('recognizes_only_the_official_negative_ok_signin_redirect', 0, (): void => {
      const client: ResponseFixtureClient = new ResponseFixtureClient();
      expect(client.classify(200, '{"ok":-100,"url":"https://passport.weibo.com/sso/signin?entry=mweibo"}').authRequired).assertTrue();
      expect(client.classify(200, '{"ok":-100,"url":"https://passport.weibo.cn/signin/login"}').authRequired).assertTrue();
      expect(client.classify(200, '{"ok":-100,"url":"https://passport.weibo.com.evil.test/sso/signin"}').authRequired).assertFalse();
      expect(client.classify(200, '{"ok":-100,"url":"javascript:alert(1)"}').authRequired).assertFalse();
    });

    it('preserves_other_failure_categories_and_successful_empty_pages', 0, (): void => {
      const client: ResponseFixtureClient = new ResponseFixtureClient();
      expect(client.classify(200, '{"ok":0,"msg":"请先登录"}').failureKind).assertEqual(ApiFailureKind.AUTH_EXPIRED);
      expect(client.classify(200, '{"ok":-2,"msg":"拒绝访问"}').failureKind).assertEqual(ApiFailureKind.API_REJECTED);
      expect(client.classify(432, '').failureKind).assertEqual(ApiFailureKind.HTTP_STATUS);
      expect(client.classify(200, '{"ok":1,"data":{"cards":[]}}').success).assertTrue();
      expect(client.classify(200, '{"data":[]}').success).assertTrue();
    });

    it('propagates_rejected_hot_feed_through_repository_and_allows_manual_recovery', 0, async (): Promise<void> => {
      const client: ResponseFixtureClient = new ResponseFixtureClient();
      client.body = '{"ok":-100,"url":"https://passport.weibo.com/sso/signin"}';
      const repository: ResponseFeedRepository = new ResponseFeedRepository(client);
      const model: FeedViewModel = new FeedViewModel(repository);
      await model.refresh(FeedKind.HOT);
      expect(model.hot.state).assertEqual(LoadState.ERROR);
      expect(model.hot.authRequired).assertTrue();
      expect(model.hot.posts.length).assertEqual(0);
      client.body = '{"ok":1,"data":{"cards":[]}}';
      await model.refresh(FeedKind.HOT);
      expect(model.hot.state).assertEqual(LoadState.EMPTY);
      expect(model.hot.authRequired).assertFalse();
    });
  });
}
