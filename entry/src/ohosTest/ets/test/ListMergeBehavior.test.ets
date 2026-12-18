import { CommentRepliesRepository, CommentRepliesViewModel } from '../../../main/ets/viewmodel/CommentRepliesViewModel';
import { describe, expect, it } from '@ohos/hypium';
import { CommentLoadMode, CommentPageResult, FeedKind, PageResult, Result, SearchKind,
  WeiboComment, WeiboPost, WeiboUser } from '../../../main/ets/model/WeiboModels';
import { NotificationKind, NotificationPageResult, WeiboNotification } from '../../../main/ets/model/NotificationModels';
import { FeedRepository, FeedViewModel } from '../../../main/ets/viewmodel/FeedViewModel';
import { SearchRepository, SearchViewModel } from '../../../main/ets/viewmodel/SearchViewModel';
import { ProfileRepository, ProfileViewModel } from '../../../main/ets/viewmodel/ProfileViewModel';
import { DetailRepository, DetailViewModel } from '../../../main/ets/viewmodel/DetailViewModel';
import { PostTimelineSorter } from '../../../main/ets/service/PostTimelineSorter';
import { WeiboRepository } from '../../../main/ets/service/WeiboRepository';
import { WeiboHttpClient } from '../../../main/ets/service/WeiboHttpClient';
import { TestResultQueue } from './TestResultQueue';

class MergePostCall {
  readonly target: string;
  readonly page: number;
  readonly cursor: string;
  readonly kind: number;
  constructor(target: string, page: number, cursor: string, kind: number) {
    this.target = target;
    this.page = page;
    this.cursor = cursor;
    this.kind = kind;
  }
}

class MergePostRepository implements FeedRepository, SearchRepository, ProfileRepository {
  readonly calls: MergePostCall[] = [];
  readonly responses: TestResultQueue<PageResult<WeiboPost>> = new TestResultQueue<PageResult<WeiboPost>>();
  async feed(kind: FeedKind, page: number, cursor: string): Promise<Result<PageResult<WeiboPost>>> {
    this.calls.push(new MergePostCall('feed', page, cursor, kind));
    return await this.responses.next();
  }
  async search(keyword: string, page: number, kind: SearchKind): Promise<Result<PageResult<WeiboPost>>> {
    this.calls.push(new MergePostCall(keyword, page, '', kind));
    return await this.responses.next();
  }
  async profile(userId: string): Promise<Result<WeiboUser>> {
    const user: WeiboUser = new WeiboUser();
    user.id = userId;
    return Result.ok<WeiboUser>(user);
  }
  async userPosts(userId: string, page: number): Promise<Result<PageResult<WeiboPost>>> {
    this.calls.push(new MergePostCall(userId, page, '', 0));
    return await this.responses.next();
  }
  async follow(_userId: string, _following: boolean): Promise<Result<boolean>> {
    return Result.fail<boolean>('unexpected write');
  }
}

class MergeDetailRepository implements DetailRepository, CommentRepliesRepository {
  readonly cursors: string[] = [];
  readonly replyCursors: string[] = [];
  readonly pages: TestResultQueue<CommentPageResult> = new TestResultQueue<CommentPageResult>();
  readonly replies: TestResultQueue<PageResult<WeiboComment>> = new TestResultQueue<PageResult<WeiboComment>>();
  async postDetail(postId: string): Promise<Result<WeiboPost>> { return Result.ok<WeiboPost>(mergePost(postId)); }
  async comments(_postId: string, _mid: string, cursor: string): Promise<Result<CommentPageResult>> {
    this.cursors.push(cursor);
    return await this.pages.next();
  }
  async createCommentDetail(_postId: string, _text: string): Promise<Result<WeiboComment>> {
    return Result.fail<WeiboComment>('unexpected write');
  }
  async commentReplies(_postId: string, commentId: string, cursor: string): Promise<Result<PageResult<WeiboComment>>> {
    this.replyCursors.push(commentId + ':' + cursor);
    return await this.replies.next();
  }
}

class MergeNotificationClient extends WeiboHttpClient {
  readonly urls: string[] = [];
  readonly responses: TestResultQueue<string> = new TestResultQueue<string>();
  async get(url: string, _referer: string = ''): Promise<Result<string>> {
    this.urls.push(url);
    return await this.responses.next();
  }
}

function mergePost(id: string, text: string = 'NBA', date: string = ''): WeiboPost {
  const post: WeiboPost = new WeiboPost();
  post.id = id;
  post.text = text;
  post.createdAt = date;
  return post;
}
function mergePosts(items: WeiboPost[], cursor: string = '', more: boolean = false): Result<PageResult<WeiboPost>> {
  return Result.ok<PageResult<WeiboPost>>(new PageResult<WeiboPost>(items, cursor, more));
}
function mergePostIds(items: WeiboPost[]): string { return items.map((post: WeiboPost): string => post.id).join(','); }
function mergeComment(id: string, text: string = ''): WeiboComment {
  const comment: WeiboComment = new WeiboComment();
  comment.id = id;
  comment.text = text;
  return comment;
}
function mergeComments(items: WeiboComment[], cursor: string = '', more: boolean = false): Result<CommentPageResult> {
  return Result.ok<CommentPageResult>(new CommentPageResult(new PageResult<WeiboComment>(items, cursor, more), CommentLoadMode.HOT));
}

export default function listMergeBehaviorTest(): void {
  describe('ListMergeBehavior', () => {
    it('hot_feed_keeps_server_order_existing_duplicates_and_cursor', 0, async (): Promise<void> => {
      const repository: MergePostRepository = new MergePostRepository();
      const model: FeedViewModel = new FeedViewModel(repository);
      const old: WeiboPost = mergePost('old', 'NBA old', '2026-12-01T08:00:00+08:00');
      repository.responses.enqueue(mergePosts([old, old], 'first', true));
      await model.refresh(FeedKind.HOT);
      repository.responses.enqueue(mergePosts([mergePost('old', 'updated'), mergePost('new'), mergePost('new')], 'second', true));
      await model.loadMore();
      expect(mergePostIds(model.posts)).assertEqual('old,old,new');
      expect(model.posts[0] === old).assertTrue();
      repository.responses.enqueue(mergePosts([], '', false));
      await model.loadMore();
      expect(repository.calls[1].cursor).assertEqual('first');
      expect(repository.calls[2].cursor).assertEqual('second');
      expect(repository.calls[2].page).assertEqual(3);
      expect(model.hasMore).assertFalse();
    });

    it('following_duplicate_only_page_keeps_list_and_existing_stop_rule', 0, async (): Promise<void> => {
      const repository: MergePostRepository = new MergePostRepository();
      const model: FeedViewModel = new FeedViewModel(repository);
      const old: WeiboPost = mergePost('a');
      repository.responses.enqueue(mergePosts([old], 'first', true));
      await model.select(FeedKind.FOLLOWING);
      const original: WeiboPost[] = model.posts;
      repository.responses.enqueue(mergePosts([mergePost('a', 'updated')], 'second', true));
      await model.loadMore();
      expect(model.posts === original).assertTrue();
      expect(model.posts[0] === old).assertTrue();
      expect(model.hasMore).assertFalse();
      expect(model.current.cursor).assertEqual('second');
      await model.loadMore();
      expect(repository.calls.length).assertEqual(2);
    });

    it('comprehensive_search_filters_before_merging_and_keeps_server_order', 0, async (): Promise<void> => {
      const repository: MergePostRepository = new MergePostRepository();
      const model: SearchViewModel = new SearchViewModel(repository);
      const first: WeiboPost = mergePost('same', 'NBA first');
      repository.responses.enqueue(mergePosts([mergePost('same', 'unrelated'), first, mergePost('same', 'NBA duplicate')], '', true));
      await model.search('NBA');
      repository.responses.enqueue(mergePosts([mergePost('same', 'NBA update'), mergePost('second')], '', false));
      await model.loadMore();
      expect(mergePostIds(model.posts)).assertEqual('same,second');
      expect(model.posts[0] === first).assertTrue();
      expect(repository.calls[1].page).assertEqual(2);
      expect(repository.calls[1].target).assertEqual('NBA');
      expect(repository.calls[1].kind).assertEqual(SearchKind.COMPREHENSIVE);
    });

    it('realtime_search_sorts_after_merge_and_does_not_replace_duplicate_payloads', 0, async (): Promise<void> => {
      const repository: MergePostRepository = new MergePostRepository();
      const model: SearchViewModel = new SearchViewModel(repository);
      model.kind = SearchKind.REALTIME;
      const old: WeiboPost = mergePost('old', 'NBA', '2026-12-01T08:00:00+08:00');
      repository.responses.enqueue(mergePosts([old, mergePost('invalid')], '', true));
      await model.search('NBA');
      repository.responses.enqueue(mergePosts([mergePost('new', 'NBA', '2026-12-01T10:00:00+08:00'),
        mergePost('old', 'NBA update', '2026-12-01T12:00:00+08:00')], '', false));
      await model.loadMore();
      expect(mergePostIds(model.posts)).assertEqual('new,old,invalid');
      expect(model.posts[1] === old).assertTrue();
      expect(repository.calls[1].kind).assertEqual(SearchKind.REALTIME);
    });

    it('exact_topic_and_duplicate_only_batches_keep_manual_continue_page', 0, async (): Promise<void> => {
      const repository: MergePostRepository = new MergePostRepository();
      const model: SearchViewModel = new SearchViewModel(repository);
      model.exactTopic = 'NBA';
      repository.responses.enqueue(mergePosts([mergePost('a', '#NBA#'), mergePost('wrong', '#NBA新闻#')], '', true));
      await model.search('NBA');
      for (let page: number = 2; page <= 4; page++) {
        repository.responses.enqueue(mergePosts([mergePost('a', '#NBA# duplicate')], '', true));
      }
      await model.loadMore();
      expect(mergePostIds(model.posts)).assertEqual('a');
      expect(model.manualMoreRequired).assertTrue();
      expect(repository.calls.map((call: MergePostCall): number => call.page).join(',')).assertEqual('1,2,3,4');
      repository.responses.enqueue(mergePosts([mergePost('b', '#NBA#')], '', false));
      await model.continueFilteredSearch();
      expect(repository.calls[4].page).assertEqual(5);
      expect(mergePostIds(model.posts)).assertEqual('a,b');
      expect(model.manualMoreRequired).assertFalse();
    });

    it('duplicate_comment_page_needs_manual_continue_and_cursor_cycles_stop', 0, async (): Promise<void> => {
      const repo = new MergeDetailRepository();
      const model = new DetailViewModel(repo);
      repo.pages.enqueue(mergeComments([mergeComment('first')], 'a', true));
      repo.pages.enqueue(mergeComments([mergeComment('first')], 'b', true));
      repo.pages.enqueue(mergeComments([mergeComment('second')], 'a', true));
      await model.load(mergePost('post'));
      await model.loadMoreComments();
      expect(model.manualComments).assertTrue();
      await model.loadMoreComments();
      expect(model.comments.length).assertEqual(2);
      expect(model.commentsHasMore).assertFalse();
      expect(model.stalledComments).assertTrue();
    });

    it('comment_pages_keep_existing_objects_and_advance_server_cursor', 0, async (): Promise<void> => {
      const repository: MergeDetailRepository = new MergeDetailRepository();
      const model: DetailViewModel = new DetailViewModel(repository);
      const old: WeiboComment = mergeComment('c1', 'original');
      const next: WeiboComment = mergeComment('c2', 'first-new');
      repository.pages.enqueue(mergeComments([old], 'next', true));
      await model.load(mergePost('post'));
      repository.pages.enqueue(mergeComments([mergeComment('c1', 'updated'), next, mergeComment('c2')], 'last', true));
      await model.loadMoreComments();
      expect(model.comments.map((item: WeiboComment): string => item.id).join(',')).assertEqual('c1,c2');
      expect(model.comments[0] === old).assertTrue();
      expect(model.comments[1] === next).assertTrue();
      repository.pages.enqueue(mergeComments([]));
      await model.loadMoreComments();
      expect(repository.cursors.join(',')).assertEqual(',next,last');
      expect(model.commentsHasMore).assertFalse();
    });

    it('reply_deduplication_is_scoped_to_each_parent_and_failure_retries_cursor', 0, async (): Promise<void> => {
      const repository: MergeDetailRepository = new MergeDetailRepository();
      const model: CommentRepliesViewModel = new CommentRepliesViewModel(repository);
      const parent: WeiboComment = mergeComment('parent');
      const other: WeiboComment = mergeComment('other-parent');
      const first: WeiboComment = mergeComment('same', 'first');
      repository.replies.enqueue(Result.ok<PageResult<WeiboComment>>(new PageResult<WeiboComment>([first], 'next', true)));
      await model.open('post', parent);
      repository.replies.enqueue(Result.fail<PageResult<WeiboComment>>('offline'));
      await model.loadMore();
      repository.replies.enqueue(Result.ok<PageResult<WeiboComment>>(new PageResult<WeiboComment>([mergeComment('same'), mergeComment('new')], '', false)));
      await model.loadMore();
      expect(model.items.map((item: WeiboComment): string => item.id).join(',')).assertEqual('same,new');
      expect(model.items[0] === first).assertTrue();
      repository.replies.enqueue(Result.ok<PageResult<WeiboComment>>(new PageResult<WeiboComment>([mergeComment('same', 'other')])));
      await model.open('post', other);
      expect(model.items[0].text).assertEqual('other');
      expect(repository.replyCursors.join(',')).assertEqual('parent:,parent:next,parent:next,other-parent:');
    });

    it('profile_keeps_newest_first_and_page_number_after_unique_merge', 0, async (): Promise<void> => {
      const repository: MergePostRepository = new MergePostRepository();
      const model: ProfileViewModel = new ProfileViewModel(repository);
      const old: WeiboPost = mergePost('old', 'NBA', '2026-12-01T08:00:00+08:00');
      repository.responses.enqueue(mergePosts([old], '', true));
      await model.load('user');
      repository.responses.enqueue(mergePosts([mergePost('old', 'updated'),
        mergePost('new', 'NBA', '2026-12-01T10:00:00+08:00')], '', false));
      await model.loadMore();
      expect(mergePostIds(model.posts)).assertEqual('new,old');
      expect(model.posts[1] === old).assertTrue();
      expect(repository.calls[1].page).assertEqual(2);
      expect(repository.calls[1].target).assertEqual('user');
    });

    it('timeline_no_new_posts_preserves_reference_and_does_not_resort', 0, (): void => {
      const current: WeiboPost[] = [mergePost('old', '', '2026-12-01T08:00:00+08:00'),
        mergePost('new', '', '2026-12-01T10:00:00+08:00')];
      expect(PostTimelineSorter.mergeNewestFirst(current, [mergePost('old', 'updated')]) === current).assertTrue();
      expect(PostTimelineSorter.mergeNewestFirst(current, []) === current).assertTrue();
      expect(mergePostIds(current)).assertEqual('old,new');
    });

    it('timeline_new_items_keep_stable_ties_invalid_dates_and_original_payloads', 0, (): void => {
      const old: WeiboPost = mergePost('a', '', '2026-12-01T08:00:00+08:00');
      const current: WeiboPost[] = [old, old, mergePost('invalid')];
      const result: WeiboPost[] = PostTimelineSorter.mergeNewestFirst(current,
        [mergePost('b', '', old.createdAt), mergePost('a', '', '2026-12-01T12:00:00+08:00'), mergePost('invalid2')]);
      expect(mergePostIds(result)).assertEqual('a,a,b,invalid,invalid2');
      expect(result[0] === old).assertTrue();
      expect(current.length).assertEqual(3);
    });

    it('mention_sources_merge_by_id_with_primary_priority_and_cursor', 0, async (): Promise<void> => {
      const client: MergeNotificationClient = new MergeNotificationClient();
      client.responses.enqueue(Result.ok<string>('{"data":{"list":[{"id":"same","text":"primary"}],"next_cursor":"primary"}}'));
      client.responses.enqueue(Result.ok<string>('{"data":{"list":[{"id":"same","text":"secondary"},{"id":"second"}],"next_cursor":"secondary"}}'));
      const result: Result<NotificationPageResult> = await new WeiboRepository(client).notifications(NotificationKind.MENTION, 4);
      expect(result.success).assertTrue();
      if (result.data === undefined) { return; }
      expect(result.data.items.map((item: WeiboNotification): string => item.id).join(',')).assertEqual('same,second');
      expect(result.data.items[0].text).assertEqual('primary');
      expect(result.data.nextCursor).assertEqual('primary');
      expect(result.data.nextPage).assertEqual(5);
      expect(result.data.hasMore).assertTrue();
      expect(client.urls[0].endsWith('/ajax/statuses/mentions?page=4')).assertTrue();
      expect(client.urls[1].endsWith('/ajax/comments/mentions?page=4')).assertTrue();
    });

    it('mention_secondary_cursor_and_exhaustion_metadata_stay_unchanged', 0, async (): Promise<void> => {
      const client: MergeNotificationClient = new MergeNotificationClient();
      const repository: WeiboRepository = new WeiboRepository(client);
      client.responses.enqueue(Result.ok<string>('{"data":{"list":[]}}'));
      client.responses.enqueue(Result.ok<string>('{"data":{"list":[],"next_cursor":"secondary"}}'));
      const more: Result<NotificationPageResult> = await repository.notifications(NotificationKind.MENTION, 2);
      expect(more.data?.nextCursor).assertEqual('secondary');
      expect(more.data?.hasMore).assertTrue();
      expect(more.data?.nextPage).assertEqual(3);
      client.responses.enqueue(Result.ok<string>('{"data":{"list":[]}}'));
      client.responses.enqueue(Result.ok<string>('{"data":{"list":[]}}'));
      const end: Result<NotificationPageResult> = await repository.notifications(NotificationKind.MENTION, 3);
      expect(end.data?.nextPage).assertEqual(3);
      expect(end.data?.hasMore).assertFalse();
      expect(end.data?.nextCursor).assertEqual('');
    });
  });
}
