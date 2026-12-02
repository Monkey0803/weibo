import { describe, expect, it } from '@ohos/hypium';
import { LoadState, PageResult, Result, SocialListKind, WeiboUser } from '../../../main/ets/model/WeiboModels';
import { SocialListRepository, SocialListViewModel } from '../../../main/ets/viewmodel/SocialListViewModel';
import { TestPendingResult, TestResultQueue } from './TestResultQueue';

class SocialTestCall {
  readonly userId: string;
  readonly followers: boolean;
  readonly page: number;
  constructor(userId: string, followers: boolean, page: number) {
    this.userId = userId;
    this.followers = followers;
    this.page = page;
  }
}

class SocialTestRepository implements SocialListRepository {
  readonly calls: SocialTestCall[] = [];
  readonly pages: TestResultQueue<PageResult<WeiboUser>> = new TestResultQueue<PageResult<WeiboUser>>();
  async socialUsers(userId: string, followers: boolean, page: number): Promise<Result<PageResult<WeiboUser>>> {
    this.calls.push(new SocialTestCall(userId, followers, page));
    return await this.pages.next();
  }
}

function socialPage(ids: string[], more: boolean = false): Result<PageResult<WeiboUser>> {
  const items: WeiboUser[] = ids.map((id: string): WeiboUser => {
    const user: WeiboUser = new WeiboUser();
    user.id = id;
    return user;
  });
  return Result.ok<PageResult<WeiboUser>>(new PageResult<WeiboUser>(items, '', more));
}

export default function socialListViewModelTest(): void {
  describe('SocialListViewModel', () => {
    it('passes_target_and_filter_and_distinguishes_empty_from_error', 0, async (): Promise<void> => {
      const repository: SocialTestRepository = new SocialTestRepository();
      const model: SocialListViewModel = new SocialListViewModel(repository);
      repository.pages.enqueue(socialPage([]));
      await model.load('target', SocialListKind.FOLLOWERS);
      expect(model.state).assertEqual(LoadState.EMPTY);
      expect(repository.calls[0].userId).assertEqual('target');
      expect(repository.calls[0].followers).assertTrue();
      repository.pages.enqueue(Result.fail<PageResult<WeiboUser>>('offline'));
      await model.load('target', SocialListKind.FOLLOWING);
      expect(repository.calls[1].followers).assertFalse();
      expect(model.state).assertEqual(LoadState.ERROR);
      expect(model.errorMessage).assertEqual('offline');
    });

    it('latest_reload_wins_even_for_same_target_and_filter', 0, async (): Promise<void> => {
      const repository: SocialTestRepository = new SocialTestRepository();
      const model: SocialListViewModel = new SocialListViewModel(repository);
      const old: TestPendingResult<PageResult<WeiboUser>> = repository.pages.defer();
      const loading: Promise<void> = model.load('target', SocialListKind.FOLLOWING);
      repository.pages.enqueue(socialPage(['fresh']));
      await model.load('target', SocialListKind.FOLLOWING);
      old.finish(socialPage(['old'], true));
      await loading;
      expect(model.users[0].id).assertEqual('fresh');
      expect(model.hasMore).assertFalse();
    });

    it('target_and_filter_switch_rejects_late_failure', 0, async (): Promise<void> => {
      const repository: SocialTestRepository = new SocialTestRepository();
      const model: SocialListViewModel = new SocialListViewModel(repository);
      const old: TestPendingResult<PageResult<WeiboUser>> = repository.pages.defer();
      const loading: Promise<void> = model.load('old-target', SocialListKind.FOLLOWING);
      repository.pages.enqueue(socialPage(['fresh']));
      await model.load('new-target', SocialListKind.FOLLOWERS);
      old.finish(Result.fail<PageResult<WeiboUser>>('old error'));
      await loading;
      expect(model.users[0].id).assertEqual('fresh');
      expect(model.state).assertEqual(LoadState.READY);
      expect(model.errorMessage).assertEqual('');
    });

    it('pagination_failure_preserves_content_and_retry_page_then_deduplicates', 0, async (): Promise<void> => {
      const repository: SocialTestRepository = new SocialTestRepository();
      const model: SocialListViewModel = new SocialListViewModel(repository);
      repository.pages.enqueue(socialPage(['u1'], true));
      await model.load('target', SocialListKind.FOLLOWING);
      const page: TestPendingResult<PageResult<WeiboUser>> = repository.pages.defer();
      const loading: Promise<void> = model.loadMore();
      await model.loadMore();
      expect(repository.calls.length).assertEqual(2);
      page.finish(Result.fail<PageResult<WeiboUser>>('offline'));
      await loading;
      expect(model.users[0].id).assertEqual('u1');
      expect(model.state).assertEqual(LoadState.READY);
      expect(model.loadMoreFailed).assertTrue();
      expect(model.loadMoreErrorMessage).assertEqual('offline');
      repository.pages.enqueue(socialPage(['u1', 'u2']));
      await model.loadMore();
      expect(repository.calls[1].page).assertEqual(2);
      expect(repository.calls[2].page).assertEqual(2);
      expect(model.users.map((user: WeiboUser): string => user.id).join(',')).assertEqual('u1,u2');
      expect(model.loadMoreFailed).assertFalse();
      expect(model.loadingMore).assertFalse();
      await model.loadMore();
      expect(repository.calls.length).assertEqual(3);
    });

    it('reload_resets_pagination_and_rejects_previous_page', 0, async (): Promise<void> => {
      const repository: SocialTestRepository = new SocialTestRepository();
      const model: SocialListViewModel = new SocialListViewModel(repository);
      repository.pages.enqueue(socialPage(['old-first'], true));
      await model.load('target', SocialListKind.FOLLOWING);
      const old: TestPendingResult<PageResult<WeiboUser>> = repository.pages.defer();
      const loading: Promise<void> = model.loadMore();
      repository.pages.enqueue(socialPage(['new-first'], true));
      await model.load('target', SocialListKind.FOLLOWING);
      old.finish(socialPage(['old-second']));
      await loading;
      expect(model.users[0].id).assertEqual('new-first');
      expect(model.loadingMore).assertFalse();
      repository.pages.enqueue(socialPage(['new-second']));
      await model.loadMore();
      expect(repository.calls[3].page).assertEqual(2);
      expect(model.users[1].id).assertEqual('new-second');
    });
  });
}
