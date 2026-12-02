import { describe, it, expect } from '@ohos/hypium';
import { WeiboPost } from '../../../main/ets/model/WeiboModels';
import { PostInteractionState, PostInteractionViewModel } from '../../../main/ets/viewmodel/PostInteractionViewModel';

export default function postInteractionViewModelTest() {
  describe('PostInteractionViewModel', () => {
    it('keeps_each_post_in_an_independent_observable_state', 0, () => {
      const first: WeiboPost = new WeiboPost();
      first.id = 'post-1';
      first.likesCount = 3;
      const second: WeiboPost = new WeiboPost();
      second.id = 'post-2';
      second.likesCount = 7;
      const viewModel: PostInteractionViewModel = new PostInteractionViewModel();
      const firstState: PostInteractionState | undefined = viewModel.stateFor(first);
      const secondState: PostInteractionState | undefined = viewModel.stateFor(second);
      expect(firstState !== undefined).assertTrue();
      expect(secondState !== undefined).assertTrue();
      if (firstState !== undefined && secondState !== undefined) {
        firstState.liked = true;
        firstState.likesCount += 1;
        expect(viewModel.liked(first)).assertTrue();
        expect(viewModel.likesCount(first)).assertEqual(4);
        expect(viewModel.liked(second)).assertFalse();
        expect(viewModel.likesCount(second)).assertEqual(7);
      }
    });

    it('clears_cached_interaction_state_for_a_new_session', 0, () => {
      const post: WeiboPost = new WeiboPost();
      post.id = 'post-clear';
      const viewModel: PostInteractionViewModel = new PostInteractionViewModel();
      const before: PostInteractionState | undefined = viewModel.stateFor(post);
      viewModel.clear();
      const after: PostInteractionState | undefined = viewModel.stateFor(post);
      expect(before !== undefined).assertTrue();
      expect(after !== undefined).assertTrue();
      expect(before !== after).assertTrue();
    });
  });
}
