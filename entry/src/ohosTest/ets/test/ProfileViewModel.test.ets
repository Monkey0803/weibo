import { describe, it, expect } from '@ohos/hypium';
import { ApiFailureKind, PageResult, Result, WeiboPost, WeiboUser, LoadState } from '../../../main/ets/model/WeiboModels';
import { ProfileViewModel, ProfileRepository, isProfilePostPageEmpty } from '../../../main/ets/viewmodel/ProfileViewModel';

class RetryProfileRepository implements ProfileRepository {
  profiles: number = 0;
  pages: number = 0;
  async profile(_id: string): Promise<Result<WeiboUser>> {
    this.profiles++;
    return Result.ok<WeiboUser>(new WeiboUser());
  }
  async userPosts(_id: string, _page: number): Promise<Result<PageResult<WeiboPost>>> {
    this.pages++;
    if (this.pages === 1) { return Result.fail<PageResult<WeiboPost>>('', false, ApiFailureKind.NETWORK); }
    return Result.ok<PageResult<WeiboPost>>(new PageResult<WeiboPost>([new WeiboPost()], '', false));
  }
  async follow(_id: string, _following: boolean): Promise<Result<boolean>> { return Result.fail<boolean>(''); }
}

export default function profileViewModelTest(): void {
  describe('ProfileViewModel', () => {
    it('retries_posts_without_reloading_a_successful_profile', 0, async (): Promise<void> => {
      const repository = new RetryProfileRepository();
      const model = new ProfileViewModel(repository);
      await model.load('user');
      expect(model.postsState).assertEqual(LoadState.ERROR);
      expect(model.postsKind).assertEqual(ApiFailureKind.NETWORK);
      await model.retry();
      expect(repository.profiles).assertEqual(1);
      expect(model.postsState).assertEqual(LoadState.READY);
    });

    it('treats_no_profile_posts_as_an_empty_page', 0, () => {
      const empty: Result<PageResult<WeiboPost>> = Result.fail<PageResult<WeiboPost>>(
        '这里还没有内容', false, ApiFailureKind.API_REJECTED);
      const noData: Result<PageResult<WeiboPost>> = Result.fail<PageResult<WeiboPost>>(
        '暂无数据。', false, ApiFailureKind.API_REJECTED);
      expect(isProfilePostPageEmpty(empty)).assertTrue();
      expect(isProfilePostPageEmpty(noData)).assertTrue();
    });

    it('keeps_real_profile_post_failures_visible', 0, () => {
      const network: Result<PageResult<WeiboPost>> = Result.fail<PageResult<WeiboPost>>(
        '这里还没有内容', false, ApiFailureKind.NETWORK);
      const permission: Result<PageResult<WeiboPost>> = Result.fail<PageResult<WeiboPost>>(
        '没有数据访问权限', false, ApiFailureKind.API_REJECTED);
      const forbidden: Result<PageResult<WeiboPost>> = Result.fail<PageResult<WeiboPost>>(
        '暂无数据', true, ApiFailureKind.API_REJECTED, 403);
      expect(isProfilePostPageEmpty(network)).assertFalse();
      expect(isProfilePostPageEmpty(permission)).assertFalse();
      expect(isProfilePostPageEmpty(forbidden)).assertFalse();
    });
  });
}
