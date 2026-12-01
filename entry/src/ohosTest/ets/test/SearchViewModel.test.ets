import { describe, expect, it } from '@ohos/hypium';
import { LoadState, PageResult, Result, SearchKind, WeiboPost } from '../../../main/ets/model/WeiboModels';
import { SearchRepository, SearchViewModel } from '../../../main/ets/viewmodel/SearchViewModel';

class SequenceSearchRepository implements SearchRepository {
  readonly requestedPages: number[] = [];
  private readonly pages: PageResult<WeiboPost>[];

  constructor(pages: PageResult<WeiboPost>[]) {
    this.pages = pages;
  }

  async search(_keyword: string, page: number,
    _kind: SearchKind): Promise<Result<PageResult<WeiboPost>>> {
    this.requestedPages.push(page);
    const result: PageResult<WeiboPost> | undefined = this.pages[page - 1];
    if (result === undefined) {
      return Result.fail<PageResult<WeiboPost>>('missing test page');
    }
    return Result.ok<PageResult<WeiboPost>>(result);
  }
}

function post(id: string, text: string): WeiboPost {
  const value: WeiboPost = new WeiboPost();
  value.id = id;
  value.text = text;
  return value;
}

export default function searchViewModelTest() {
  describe('SearchViewModel', () => {
    it('skips_unrelated_pages_until_a_matching_post_is_found', 0, async (): Promise<void> => {
      const repository: SequenceSearchRepository = new SequenceSearchRepository([
        new PageResult<WeiboPost>([post('car', 'AMG C 63 S E PERFORMANCE')], '', true),
        new PageResult<WeiboPost>([post('basketball', 'NBA 总决赛赛程')], '', false)
      ]);
      const viewModel: SearchViewModel = new SearchViewModel(repository);

      await viewModel.search('NBA');

      expect(repository.requestedPages.join(',')).assertEqual('1,2');
      expect(viewModel.posts.length).assertEqual(1);
      expect(viewModel.posts[0].id).assertEqual('basketball');
      expect(viewModel.state).assertEqual(LoadState.READY);
      expect(viewModel.manualMoreRequired).assertFalse();
    });

    it('offers_continue_after_three_unrelated_pages_and_resumes_from_the_next_page', 0,
      async (): Promise<void> => {
        const repository: SequenceSearchRepository = new SequenceSearchRepository([
          new PageResult<WeiboPost>([post('car-1', '汽车内容一')], '', true),
          new PageResult<WeiboPost>([post('car-2', '汽车内容二')], '', true),
          new PageResult<WeiboPost>([post('car-3', '汽车内容三')], '', true),
          new PageResult<WeiboPost>([post('basketball', '今天的 NBA 新闻')], '', false)
        ]);
        const viewModel: SearchViewModel = new SearchViewModel(repository);

        await viewModel.search('NBA');

        expect(repository.requestedPages.join(',')).assertEqual('1,2,3');
        expect(viewModel.posts.length).assertEqual(0);
        expect(viewModel.state).assertEqual(LoadState.EMPTY);
        expect(viewModel.manualMoreRequired).assertTrue();

        await viewModel.continueFilteredSearch();

        expect(repository.requestedPages.join(',')).assertEqual('1,2,3,4');
        expect(viewModel.posts.length).assertEqual(1);
        expect(viewModel.posts[0].id).assertEqual('basketball');
        expect(viewModel.manualMoreRequired).assertFalse();
      });
  });
}
