import { PostCategory, PostFilter } from '../../../main/ets/service/PostFilter';
import { WeiboMediaKind } from '../../../main/ets/model/WeiboModels';
import { describe, expect, it } from '@ohos/hypium';
import { ReadingStore, ReadingStorage } from '../../../main/ets/service/ReadingStore';
import { FeedViewModel, FeedRepository } from '../../../main/ets/viewmodel/FeedViewModel';
import { FeedKind, PageResult, Result, WeiboPost } from '../../../main/ets/model/WeiboModels';

class ReadingFeed implements FeedRepository {
  async feed(kind: FeedKind, _page: number, _cursor: string): Promise<Result<PageResult<WeiboPost>>> {
    const head = new WeiboPost();
    head.id = 'head';
    const item = new WeiboPost();
    item.id = kind === FeedKind.HOT ? 'hot-item' : 'following-item';
    return Result.ok<PageResult<WeiboPost>>(new PageResult<WeiboPost>([head, item], '', false));
  }
}

class ReadingMemory implements ReadingStorage {
  values: Map<string, string> = new Map<string, string>();
  read(key: string): string { return this.values.get(key) ?? ''; }
  failures: (() => void)[] = [];
  write(key: string, value: string, onFailure: () => void = (): void => {}): void {
    this.values.set(key, value);
    this.failures.push(onFailure);
  }
}

export default function readingStoreTest(): void {
  describe('ReadingStore', () => {
    it('protects_position_only_history_and_restores_on_failed_clear', 0, (): void => {
      const memory = new ReadingMemory();
      const store = new ReadingStore(memory);
      store.setAccount('one');
      store.enable(true);
      expect(store.hasReadingData()).assertFalse();
      store.savePositions('anchor', '');
      expect(store.hasReadingData()).assertTrue();
      store.enable(false);
      expect(store.hasReadingData()).assertFalse();
      memory.failures[memory.failures.length - 1]();
      expect(store.failed).assertTrue();
      expect(store.data.enabled).assertTrue();
      expect(store.data.hotAnchor).assertEqual('anchor');
      store.setAccount('two');
      expect(store.hasReadingData()).assertFalse();
    });

    it('upgrades_legacy_entries_and_restores_both_positions_after_restart', 0, (): void => {
      const memory = new ReadingMemory();
      memory.write('guest', '{"enabled":true,"history":[{"id":"123","author":"a","text":"old"}],"hot":[],"rules":[]}');
      const store = new ReadingStore(memory);
      store.setAccount('');
      expect(store.data.history[0].text).assertEqual('old');
      expect(store.data.followingAnchor).assertEqual('');
      store.savePositions('hot', 'following');
      const restored = new ReadingStore(memory);
      restored.setAccount('');
      expect(restored.data.hotAnchor).assertEqual('hot');
      expect(restored.data.followingAnchor).assertEqual('following');
      restored.enable(false);
      restored.setAccount('other');
      restored.setAccount('');
      expect(restored.data.followingAnchor + restored.data.hotAnchor).assertEqual('');
    });

    it('reads_loaded_text_and_searches_quotes_without_saving_media_or_interactions', 0, (): void => {
      const memory = new ReadingMemory();
      const store = new ReadingStore(memory);
      store.setAccount('one');
      store.enable(true);
      const post = new WeiboPost();
      post.user.name = 'Reader';
      post.id = '123';
      post.text = 'x'.repeat(500);
      post.repost = new WeiboPost();
      post.repost.text = 'Quoted';
      post.repost.user.avatarUrl = 'private-media';
      store.visit(post);
      store.cacheHot([post]);
      store.cacheHot([]);
      post.text += 'FULL';
      store.enrich(post, store.accountRevision);
      const restored = new ReadingStore(memory);
      restored.setAccount('one');
      expect(restored.search(restored.data.history, ' reader ').length).assertEqual(1);
      expect(restored.search(restored.data.history, 'quoted').length).assertEqual(1);
      expect(restored.search(restored.data.hot, 'full')[0].text).assertEqual(post.text);
      expect(memory.read('user_one').includes('private-media')).assertFalse();
      restored.savePositions('123', '456');
      restored.remove('123');
      expect(restored.data.hot.length + restored.data.history.length).assertEqual(0);
      expect(restored.data.hotAnchor).assertEqual('');
      expect(restored.data.followingAnchor).assertEqual('456');
    });

    it('ignores_late_details_after_clear_or_account_round_trip', 0, (): void => {
      const store = new ReadingStore(new ReadingMemory());
      const post = new WeiboPost();
      post.id = '456';
      store.setAccount('a');
      store.enable(true);
      store.visit(post);
      const revision = store.accountRevision;
      store.setAccount('b');
      store.setAccount('a');
      post.text = 'late';
      store.enrich(post, revision);
      expect(store.data.history[0].text).assertEqual('');
      store.clear();
      store.enrich(post, store.accountRevision);
      expect(store.data.history.length).assertEqual(0);
    });

    it('limits_retention_and_does_not_split_surrogate_pairs', 0, (): void => {
      const store = new ReadingStore(new ReadingMemory());
      store.setAccount('');
      store.enable(true);
      const posts: WeiboPost[] = [];
      for (let index = 1; index <= 21; index++) {
        const post = new WeiboPost();
        post.id = index.toString();
        posts.push(post);
        store.visit(post);
      }
      posts[0].text = 'a'.repeat(8190) + '😀abc';
      store.cacheHot(posts);
      expect(store.data.history.length).assertEqual(20);
      expect(store.data.history[0].id).assertEqual('21');
      expect(store.data.hot.length).assertEqual(10);
      expect(store.data.hot[0].text).assertEqual('a'.repeat(8190) + '…');
    });

    it('rejects_invalid_quote_and_empty_author_or_source_rules', 0, (): void => {
      const memory = new ReadingMemory();
      memory.write('guest', '{"enabled":true,"history":[{"id":"123","author":"a","text":"b","quote":7}],"hot":[],"rules":[]}');
      const store = new ReadingStore(memory);
      store.setAccount('');
      expect(store.failed).assertTrue();
      expect(store.data.history.length).assertEqual(0);
      store.addRule('@');
      store.addRule('#');
      expect(store.visible(new WeiboPost())).assertTrue();
    });

    it('ignores_async_storage_failure_after_switch_but_reports_current_failure', 0, (): void => {
      const memory = new ReadingMemory();
      const store = new ReadingStore(memory);
      store.setAccount('a');
      store.enable(true);
      store.setAccount('b');
      store.enable(true);
      memory.failures[0]();
      expect(store.failed).assertFalse();
      memory.failures[1]();
      expect(store.failed).assertTrue();
    });

    it('restores_each_feed_after_a_cold_start_and_saves_only_to_the_departing_account', 0, async (): Promise<void> => {
      const memory = new ReadingMemory();
      const store = new ReadingStore(memory);
      const first = new FeedViewModel(new ReadingFeed(), store);
      first.setAccount('one');
      store.enable(true);
      first.hot.firstVisible = 'hot-item';
      first.following.firstVisible = 'following-item';
      first.setAccount('two');
      expect(store.data.hotAnchor).assertEqual('');
      const reopened = new FeedViewModel(new ReadingFeed(), new ReadingStore(memory));
      reopened.setAccount('one');
      await reopened.select(FeedKind.HOT);
      await reopened.select(FeedKind.FOLLOWING);
      expect(reopened.hot.previousAnchor).assertEqual('hot-item');
      expect(reopened.following.previousAnchor).assertEqual('following-item');
    });

    it('isolates_named_groups_and_preserves_large_string_ids', 0, (): void => {
      const memory = new ReadingMemory();
      const store = new ReadingStore(memory);
      store.setAccount('');
      expect(store.createGroup('Travel')).assertFalse();
      store.setAccount('a');
      expect(store.createGroup(' Travel ')).assertTrue();
      expect(store.createGroup('travel')).assertFalse();
      expect(store.createGroup(' ')).assertFalse();
      expect(store.createGroup('x'.repeat(17))).assertFalse();
      const id = '9007199254740993';
      store.toggleFocus(id, 'Travel');
      store.toggleFocus('other');
      store.selectGroup('Travel');
      expect(store.selectedAuthors()?.[0]).assertEqual(id);
      store.selectGroup('', true);
      expect(store.selectedAuthors()?.[0]).assertEqual('other');
      store.setAccount('b');
      expect(store.data.groups.length).assertEqual(0);
      expect(store.selectedAuthors() === undefined).assertTrue();
      store.setAccount('a');
      store.selectGroup('Travel');
      expect(store.selectedAuthors()?.[0]).assertEqual(id);
      store.toggleFocus(id, 'Travel');
      expect(store.selectedAuthors()?.length).assertEqual(0);
      store.deleteGroup('Travel');
      expect(store.activeGroup).assertEqual('');
      expect(store.data.focus[0]).assertEqual('other');
    });

    it('limits_group_count_and_members_without_evicting_another_author', 0, (): void => {
      const store = new ReadingStore(new ReadingMemory());
      store.setAccount('one');
      for (let i = 0; i < 5; i++) { expect(store.createGroup('group' + i)).assertTrue(); }
      expect(store.createGroup('sixth')).assertFalse();
      for (let i = 0; i < 51; i++) { store.toggleFocus('user' + i, 'group0'); }
      expect(store.failed).assertTrue();
      expect(store.data.groups[0].authors.length).assertEqual(50);
      expect(store.data.groups[0].authors.includes('user0')).assertTrue();
      expect(store.data.groups[1].authors.length).assertEqual(0);
      store.toggleFocus('user0', 'group0');
      expect(store.data.groups[0].authors.length).assertEqual(49);
    });

    it('caches_only_visible_following_text_and_clears_it_with_reading', 0, async (): Promise<void> => {
      const memory = new ReadingMemory();
      const store = new ReadingStore(memory);
      const feed = new FeedViewModel(new ReadingFeed(), store);
      feed.setAccount('first');
      store.enable(true);
      await feed.refresh(FeedKind.FOLLOWING);
      expect(store.data.following.length).assertEqual(2);
      expect(store.data.hot.length).assertEqual(0);
      const post = new WeiboPost();
      post.id = 'abc';
      post.text = 'short';
      post.user.avatarUrl = 'never-persist';
      store.visit(post);
      const blocked = new WeiboPost();
      blocked.id = 'blocked';
      blocked.source = ' Reader ';
      store.addRule('#Reader');
      store.cacheFeed([blocked, post, post], true);
      expect(store.data.following.length).assertEqual(1);
      expect((memory.read('user_first')).includes('never-persist')).assertFalse();
      post.text = 'complete';
      store.enrich(post, store.accountRevision);
      store.setAccount('second');
      expect(store.data.following.length).assertEqual(0);
      store.setAccount('first');
      expect(store.data.following[0].text).assertEqual('complete');
      store.remove('abc');
      expect(store.data.following.length).assertEqual(0);
      store.cacheFeed([post], true);
      store.clear();
      expect(store.data.following.length).assertEqual(0);
      store.cacheFeed([post], true);
      store.enable(false);
      expect(store.data.following.length).assertEqual(0);
      store.setAccount('');
      store.enable(true);
      store.cacheFeed([post], true);
      expect(store.data.following.length).assertEqual(0);
    });

    it('searches_quoted_authors_and_text_inside_the_selected_media_category', 0, (): void => {
      const post = new WeiboPost();
      const quote = new WeiboPost();
      quote.user.name = 'Original Author';
      quote.text = 'Quoted content';
      quote.media.kind = WeiboMediaKind.VIDEO;
      post.repost = quote;
      expect(PostFilter.matches(post, PostCategory.VIDEOS, ' ORIGINAL ')).assertTrue();
      expect(PostFilter.matches(post, PostCategory.ALL, 'content')).assertTrue();
      expect(PostFilter.matches(post, PostCategory.IMAGES, 'content')).assertFalse();
    });

    it('does_not_repopulate_cleared_offline_text_from_a_pending_refresh', 0, async (): Promise<void> => {
      const store = new ReadingStore(new ReadingMemory());
      const feed = new FeedViewModel(new ReadingFeed(), store);
      feed.setAccount('a');
      store.enable(true);
      const pending = feed.refresh(FeedKind.FOLLOWING);
      store.clear();
      await pending;
      expect(feed.following.posts.length).assertEqual(2);
      expect(store.data.following.length).assertEqual(0);
      const stale = feed.refresh(FeedKind.FOLLOWING);
      feed.setAccount('b');
      store.enable(true);
      await stale;
      expect(store.data.following.length).assertEqual(0);
      await feed.refresh(FeedKind.FOLLOWING);
      expect(store.data.following.length).assertEqual(2);
    });

    it('limits_both_offline_lists_and_upgrades_saved_data_without_groups', 0, (): void => {
      const memory = new ReadingMemory();
      memory.write('user_a', '{"enabled":true,"history":[],"hot":[],"rules":[],"focus":["one"]}');
      const store = new ReadingStore(memory);
      store.setAccount('a');
      expect(store.data.focus[0]).assertEqual('one');
      expect(store.data.following.length + store.data.groups.length).assertEqual(0);
      const posts: WeiboPost[] = [];
      for (let index = 0; index < 15; index++) {
        const post = new WeiboPost();
        post.id = index.toString();
        posts.push(post);
      }
      store.cacheHot(posts);
      store.cacheFeed(posts, true);
      expect(store.data.following.length).assertEqual(10);
      expect(store.data.hot.length).assertEqual(10);
      store.remove('5');
      expect(store.data.following.length).assertEqual(9);
      expect(store.data.hot.length).assertEqual(9);
    });

    it('focus_and_font_are_local_to_each_account', 0, (): void => {
      const store = new ReadingStore(new ReadingMemory());
      store.setAccount('a');
      store.useLarge(true);
      store.toggleFocus('9007199254740993');
      store.focusOnly = true;
      store.setAccount('b');
      expect(store.data.focus.length).assertEqual(0);
      expect(store.focusOnly).assertFalse();
      expect(store.data.large).assertFalse();
      store.setAccount('a');
      expect(store.data.large).assertTrue();
      expect(store.data.focus[0]).assertEqual('9007199254740993');
      store.clearFocus();
      expect(store.data.focus.length).assertEqual(0);
    });

    it('matches_loaded_category_and_author_without_mutation', 0, (): void => {
      const post = new WeiboPost();
      post.user.name = 'Author';
      post.repost = new WeiboPost();
      post.repost.media.kind = WeiboMediaKind.VIDEO;
      expect(PostFilter.matches(post, PostCategory.VIDEOS, 'author')).assertTrue();
      expect(PostFilter.matches(post, PostCategory.IMAGES)).assertFalse();
      expect(PostFilter.matches(post, PostCategory.ALL, 'other')).assertFalse();
    });

    it('isolates_snapshots_and_clears_on_disable', 0, () => {
      const memory = new ReadingMemory();
      const store = new ReadingStore(memory);
      store.setAccount('a');
      const post = new WeiboPost();
      post.id = '9007199254740993';
      post.text = 'public';
      post.liked = true;
      store.visit(post);
      expect(store.data.history.length).assertEqual(0);
      store.enable(true);
      store.visit(post);
      store.visit(post);
      store.cacheHot([post]);
      expect(memory.read('user_a').includes('liked')).assertFalse();
      store.setAccount('b');
      expect(store.data.history.length).assertEqual(0);
      expect(store.data.hot.length).assertEqual(0);
      store.setAccount('a');
      expect(store.data.history.length).assertEqual(1);
      expect(store.data.hot[0].id).assertEqual(post.id);
      store.enable(false);
      expect(store.data.history.length + store.data.hot.length).assertEqual(0);
    });

    it('matches_nested_text_author_and_source_without_changing_posts', 0, () => {
      const store = new ReadingStore(new ReadingMemory());
      store.setAccount('');
      const post = new WeiboPost();
      post.repost = new WeiboPost();
      post.repost.text = 'Hello World';
      post.user.id = '456';
      post.source = 'Test';
      for (const rule of ['hello', '@456', '#test']) {
        store.addRule(rule);
        expect(store.visible(post)).assertFalse();
        store.removeRule(rule);
        expect(store.visible(post)).assertTrue();
      }
      store.addRule('hello');
      store.setAccount('a');
      expect(store.visible(post)).assertTrue();
    });
  });
}
