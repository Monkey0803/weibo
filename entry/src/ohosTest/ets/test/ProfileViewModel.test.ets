import { describe, it, expect } from '@ohos/hypium';
import { ApiFailureKind, PageResult, Result, WeiboPost } from '../../../main/ets/model/WeiboModels';
import { isProfilePostPageEmpty } from '../../../main/ets/viewmodel/ProfileViewModel';

export default function profileViewModelTest() {
  describe('ProfileViewModel', () => {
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
