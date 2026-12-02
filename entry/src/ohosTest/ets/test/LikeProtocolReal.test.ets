import { describe, it, expect } from '@ohos/hypium';
import { abilityDelegatorRegistry } from '@kit.TestKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { PostInteractionViewModel } from '../../../main/ets/viewmodel/PostInteractionViewModel';
import { postInteractionStore } from '../../../main/ets/service/PostInteractionStore';
import { WeiboHttpClient } from '../../../main/ets/service/WeiboHttpClient';
import { weiboRepository } from '../../../main/ets/service/WeiboRepository';
import { FeedKind, PageResult, Result, SessionInfo, WeiboPost } from '../../../main/ets/model/WeiboModels';

/** 默认禁用；写验证必须同时显式提供模式和目标 ID，不自动重试，不导出凭据。 */
export default function likeProtocolRealTest(): void {
  const args: abilityDelegatorRegistry.AbilityDelegatorArgs = abilityDelegatorRegistry.getArguments();
  const mode: string = args.parameters['real_like_mode'] ?? args.parameters['-s real_like_mode'] ?? '';
  if (mode !== 'read' && mode !== 'restore_unliked' && mode !== 'cycle') { return; }
  describe('LikeProtocolReal', (): void => {
    it('inspects_live_protocol_only_when_explicitly_enabled', 0, async (): Promise<void> => {
      const session: Result<SessionInfo> = await weiboRepository.session();
      expect(session.success && session.data?.loggedIn === true).assertTrue();
      if (mode !== 'read') {
        const id: string = args.parameters['real_like_target'] ?? args.parameters['-s real_like_target'] ?? '';
        expect(/^\d+$/.test(id)).assertTrue();
        if (!/^\d+$/.test(id)) { return; }
        if (mode === 'restore_unliked') {
          const restored: Result<boolean> = await weiboRepository.like(id, true);
          hilog.info(0x0000, 'LikeProtocolReal', 'restore_unliked success=%{public}s failureKind=%{public}d',
            restored.success ? 'yes' : 'no', restored.failureKind);
          expect(restored.success).assertTrue();
          return;
        }
        const initial: Result<WeiboPost> = await weiboRepository.postInteractionSnapshot(id);
        expect(initial.success && initial.data?.interactionFields?.liked === true && initial.data.liked === false).assertTrue();
        if (!initial.success || initial.data?.interactionFields?.liked !== true || initial.data.liked !== false) { return; }
        const post: WeiboPost | undefined = initial.data;
        if (post === undefined) { return; }
        const interactions: PostInteractionViewModel = new PostInteractionViewModel(weiboRepository, 512, postInteractionStore);
        const created: Result<boolean> = await interactions.toggleLike(post);
        hilog.info(0x0000, 'LikeProtocolReal', 'cycle_create success=%{public}s failureKind=%{public}d',
          created.success ? 'yes' : 'no', created.failureKind);
        expect(created.success).assertTrue();
        if (!created.success) { return; }
        const started: number = Date.now();
        await new Promise<void>((resolve): void => { setTimeout(resolve, 5000); });
        hilog.info(0x0000, 'LikeProtocolReal', 'cycle_destroy afterMs=%{public}d', Date.now() - started);
        const uiLikedBeforeCancel: boolean = interactions.liked(post);
        // 即使 UI 状态出现回归，也只按已确认的服务端点赞回执取消一次，再报告断言。
        const destroyed: Result<boolean> = uiLikedBeforeCancel ? await interactions.toggleLike(post) :
          await weiboRepository.like(id, true);
        hilog.info(0x0000, 'LikeProtocolReal', 'cycle_destroy success=%{public}s failureKind=%{public}d',
          destroyed.success ? 'yes' : 'no', destroyed.failureKind);
        expect(destroyed.success).assertTrue();
        if (!destroyed.success) { return; }
        expect(uiLikedBeforeCancel).assertTrue();
        const final: Result<WeiboPost> = await weiboRepository.postInteractionSnapshot(id);
        expect(final.success && final.data?.interactionFields?.liked === true && final.data.liked === false).assertTrue();
        expect(interactions.liked(post)).assertFalse();
        hilog.info(0x0000, 'LikeProtocolReal', 'cycle_final_unliked=%{public}s', final.data?.interactionFields?.liked === true && final.data.liked === false ? 'yes' : 'no');
        return;
      }
      const client: WeiboHttpClient = new WeiboHttpClient();
      const root: Result<string> = await client.get('https://m.weibo.cn/');
      if (root.success && root.data !== undefined) {
        const pattern: RegExp = /<script[^>]+src=["']([^"']+)["']/g;
        let match: RegExpExecArray | null = pattern.exec(root.data);
        while (match !== null) {
          const address: string = match[1].split('?')[0];
          if (address.startsWith('https://h5.sinaimg.cn/') || address.startsWith('//h5.sinaimg.cn/') || address.startsWith('/')) {
            hilog.info(0x0000, 'LikeProtocolReal', 'official script: %{public}s', address);
          }
          match = pattern.exec(root.data);
        }
      }
      const posts: Result<PageResult<WeiboPost>> = await weiboRepository.userPosts(session.data?.userId ?? '', 1);
      expect(posts.success && posts.data !== undefined && posts.data.items.length > 0).assertTrue();
      if (posts.data === undefined || posts.data.items.length === 0) { return; }
      posts.data.items.slice(0, 5).forEach((item: WeiboPost, index: number): void => {
        const candidate: WeiboPost = item.repost ?? item;
        hilog.info(0x0000, 'LikeProtocolReal', 'candidate=%{public}d target=%{public}s', index, candidate.id);
      });
      const hot: Result<PageResult<WeiboPost>> = await weiboRepository.feed(FeedKind.HOT, 1, '');
      hot.data?.items.slice(0, 3).forEach((item: WeiboPost, index: number): void => {
        hilog.info(0x0000, 'LikeProtocolReal', 'hot_candidate=%{public}d target=%{public}s', index, item.id);
      });
      const first: WeiboPost = posts.data.items[0];
      const target: WeiboPost = first.repost ?? first;
      const detail: Result<WeiboPost> = await weiboRepository.postInteractionSnapshot(target.id);
      expect(detail.success).assertTrue();
      if (detail.data !== undefined) {
        hilog.info(0x0000, 'LikeProtocolReal', 'target=%{public}s liked=%{public}s likes=%{public}d',
          target.id, detail.data.liked ? 'yes' : 'no', detail.data.likesCount);
      }
    });
  });
}
