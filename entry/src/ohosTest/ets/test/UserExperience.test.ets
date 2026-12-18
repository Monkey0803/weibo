import { ListItemKeys } from '../../../main/ets/service/ListItemKeys';
import { abilityDelegatorRegistry } from '@kit.TestKit';
import { fileIo, fileUri } from '@kit.CoreFileKit';
import { ComposeDraftStore } from '../../../main/ets/service/ComposeDraftStore';
import { WeiboParser } from '../../../main/ets/service/WeiboParser';
import { SearchPostMatcher } from '../../../main/ets/service/SearchPostMatcher';
import { accountManager } from '../../../main/ets/service/AccountManager';
import { SearchViewModel, SearchRepository } from '../../../main/ets/viewmodel/SearchViewModel';
import { SearchKind, WeiboUser } from '../../../main/ets/model/WeiboModels';
import { describe, expect, it } from '@ohos/hypium';
import { ComposeDraft, ComposeDraftStorage } from '../../../main/ets/model/ComposeDraft';
import { ComposeMediaAttachment } from '../../../main/ets/model/ComposeMediaModels';
import { ComposePostRepository, ComposeViewModel } from '../../../main/ets/viewmodel/ComposeViewModel';
import { ApiFailureKind, LoadState, PageResult, Result, WeiboPost } from '../../../main/ets/model/WeiboModels';
import { FavoritesRepository, FavoritesViewModel } from '../../../main/ets/viewmodel/FavoritesViewModel';
import { SearchHistoryStore, SearchHistoryStorage } from '../../../main/ets/service/SearchHistoryStore';
import { FailurePresentation } from '../../../main/ets/service/FailurePresentation';
import { TestPendingResult, TestResultQueue } from './TestResultQueue';

class UxMemoryDrafts implements ComposeDraftStorage {
  readonly drafts: Map<string, ComposeDraft> = new Map<string, ComposeDraft>();
  fail: boolean = false;
  load(account: string): ComposeDraft { return this.drafts.get(account) ?? new ComposeDraft(); }
  save(account: string, text: string, attachments: ComposeMediaAttachment[]): boolean {
    if (this.fail) { return false; }
    const draft: ComposeDraft = new ComposeDraft(); draft.text = text; draft.attachments = attachments.slice();
    this.drafts.set(account, draft); return true;
  }
  clear(account: string): boolean { if (this.fail) { return false; } this.drafts.delete(account); return true; }
}
class UxComposeRepository implements ComposePostRepository {
  readonly posts: TestResultQueue<WeiboPost> = new TestResultQueue<WeiboPost>();
  async uploadPicture(_path: string, _name: string, _type: string): Promise<Result<string>> { return Result.ok<string>('pic'); }
  async publish(_text: string, _ids: string[]): Promise<Result<WeiboPost>> { return await this.posts.next(); }
}
class UxFavoritesRepository implements FavoritesRepository {
  readonly pages: TestResultQueue<PageResult<WeiboPost>> = new TestResultQueue<PageResult<WeiboPost>>();
  readonly requests: number[] = [];
  async favorites(_account: string, page: number): Promise<Result<PageResult<WeiboPost>>> {
    this.requests.push(page); return await this.pages.next();
  }
}
class UxHistoryStorage implements SearchHistoryStorage {
  values: Map<string, string[]> = new Map<string, string[]>();
  read(account: string): string[] { return this.values.get(account) ?? []; }
  write(account: string, values: string[]): boolean { this.values.set(account, values.slice()); return true; }
}
class UxUserSearchRepository implements SearchRepository {
  readonly users: TestResultQueue<PageResult<WeiboUser>> = new TestResultQueue<PageResult<WeiboUser>>();
  readonly posts: TestResultQueue<PageResult<WeiboPost>> = new TestResultQueue<PageResult<WeiboPost>>();
  async search(_keyword: string, _page: number, _kind: SearchKind): Promise<Result<PageResult<WeiboPost>>> { return await this.posts.next(); }
  async searchUsers(_keyword: string, _page: number): Promise<Result<PageResult<WeiboUser>>> { return await this.users.next(); }
}
function uxUserPage(id: string): Result<PageResult<WeiboUser>> {
  const user: WeiboUser = new WeiboUser(); user.id = id; user.name = 'user';
  return Result.ok<PageResult<WeiboUser>>(new PageResult<WeiboUser>([user], '', true));
}
function uxPage(ids: string[], more: boolean = false): Result<PageResult<WeiboPost>> {
  return Result.ok<PageResult<WeiboPost>>(new PageResult<WeiboPost>(ids.map((id: string): WeiboPost => {
    const post: WeiboPost = new WeiboPost(); post.id = id; return post;
  }), '', more));
}
export default function userExperienceTest(): void {
  describe('UserExperience', () => {
    it('native_draft_images_survive_cache_removal_and_missing_image_keeps_text', 0, (): void => {
      const context = abilityDelegatorRegistry.getAbilityDelegator().getAppContext();
      const store: ComposeDraftStore = new ComposeDraftStore(); store.initialize(context);
      const path: string = context.cacheDir + '/compose_ux_native.png';
      const file: fileIo.File = fileIo.openSync(path, fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.TRUNC);
      try { fileIo.writeSync(file.fd, 'fixture'); } finally { fileIo.closeSync(file); }
      const image: ComposeMediaAttachment = new ComposeMediaAttachment('ux-image', path, fileUri.getUriFromPath(path), 'compose_ux_native.png', 'image/png');
      try {
        expect(store.save('ux-native', 'important text', [image])).assertTrue();
        fileIo.unlinkSync(path); const restored: ComposeDraft = store.load('ux-native');
        expect(restored.text).assertEqual('important text'); expect(restored.attachments.length).assertEqual(1);
        expect(fileIo.readTextSync(restored.attachments[0].path)).assertEqual('fixture');
        fileIo.unlinkSync(context.filesDir + '/compose-drafts/ux-native/compose_ux_native.png');
        const partial: ComposeDraft = store.load('ux-native');
        expect(partial.text).assertEqual('important text'); expect(partial.missingAttachmentCount).assertEqual(1);
      } finally { store.clear('ux-native'); if (fileIo.accessSync(path)) { fileIo.unlinkSync(path); } }
    });
    it('successful_publish_clears_draft_and_cleanup_failure_blocks_resend', 0, async (): Promise<void> => {
      const previous: string = accountManager.activeUserId; accountManager.activeUserId = 'ux-publish-test';
      try {
        const repo: UxComposeRepository = new UxComposeRepository(); const storage: UxMemoryDrafts = new UxMemoryDrafts();
        const editor: ComposeViewModel = new ComposeViewModel(repo, storage); editor.restoreDraft('ux-publish-test');
        editor.text = 'publish'; editor.saveDraft(); storage.fail = true;
        repo.posts.enqueue(Result.ok<WeiboPost>(new WeiboPost())); expect((await editor.send()).success).assertTrue();
        expect(editor.draftCleanupPending).assertTrue(); expect(editor.canSend()).assertFalse();
        storage.fail = false; expect(editor.completePublishedDraft()).assertTrue(); expect(editor.text).assertEqual('');
        expect(storage.load('ux-publish-test').text).assertEqual('');
      } finally { accountManager.activeUserId = previous; }
    });
    it('favorites_parser_handles_array_preserves_ids_and_rejects_unknown_shapes', 0, (): void => {
      const page: PageResult<WeiboPost> = WeiboParser.parseFavorites('{"ok":1,"data":[{"id":90071992547409931,"text":"saved","user":{"id":12,"screen_name":"fixture"}}]}', 1);
      expect(page.items[0].id).assertEqual('90071992547409931'); expect(page.items[0].favorited).assertTrue();
      expect(page.items[0].interactionFields?.favorited).assertTrue();
      let rejected: boolean = false; try { WeiboParser.parseFavorites('{"ok":1,"data":{}}',1); } catch (_) { rejected = true; }
      expect(rejected).assertTrue(); expect(WeiboParser.parseFavorites('{"ok":1,"data":[]}', 1).hasMore).assertFalse();
    });
    it('favorites_deleted_string_marker_preserves_valid_rows_and_unavailable_position', 0, (): void => {
      const page: PageResult<WeiboPost> = WeiboParser.parseFavorites('{"ok":1,"count":20,"data":[{"idstr":"90071992547409933","text":"valid","user":{"id":"12"}},{"idstr":"90071992547409934","deleted":"1"},{"id":"15","text":"next","user":{"id":"13"}}]}', 1);
      expect(page.items.map((post: WeiboPost): string => post.id).join(',')).assertEqual('90071992547409933,90071992547409934,15');
      expect(page.items[0].unavailable).assertFalse(); expect(page.items[1].unavailable).assertTrue();
      expect(page.items[1].favorited).assertTrue(); expect(page.hasMore).assertTrue();
    });
    it('favorites_tombstones_ignore_stale_media_and_respect_cursor_end', 0, (): void => {
      const page: PageResult<WeiboPost> = WeiboParser.parseFavorites('{"max_id":"0","data":[{"id":"1","deleted":"1","pics":{},"source":42,"retweeted_status":false}]}', 1);
      expect(page.items.length).assertEqual(1); expect(page.items[0].unavailable).assertTrue();
      expect(page.items[0].text).assertEqual(''); expect(page.hasMore).assertFalse();
    });
    it('favorites_duplicate_identity_keeps_first_row_availability', 0, (): void => {
      const page: PageResult<WeiboPost> = WeiboParser.parseFavorites('{"data":[{"id":"1","text":"valid","user":{"id":"12"}},{"id":"1","deleted":"1"},{"id":"2","deleted":"1"},{"id":"2","user":{"id":"12"}}]}', 1);
      expect(page.items.length).assertEqual(2); expect(page.items[0].unavailable).assertFalse();
      expect(page.items[1].unavailable).assertTrue();
    });
    it('favorites_rejects_unmarked_missing_author_and_missing_identity', 0, (): void => {
      for (const content of ['{"data":[{"id":"1"}]}', '{"data":[{"deleted":"1"}]}', '{"data":[null]}', '{"data":[{"id":"1","deleted":"0"}]}']) {
        let rejected: boolean = false; try { WeiboParser.parseFavorites(content, 1); } catch (_) { rejected = true; }
        expect(rejected).assertTrue();
      }
      const page: PageResult<WeiboPost> = WeiboParser.parseFavorites('{"data":[{"id":"1","deleted":"1"}]}', 1);
      expect(page.items.length).assertEqual(1); expect(page.items[0].unavailable).assertTrue(); expect(page.hasMore).assertTrue();
    });
    it('search_users_parse_nested_cards_and_clear_query_rejects_late_result', 0, async (): Promise<void> => {
      const parsed: PageResult<WeiboUser> = WeiboParser.parseSearchUsers('{"ok":1,"data":{"cards":[{"card_group":[{"user":{"id":90071992547409933,"screen_name":"fixture"}}]}]}}');
      expect(parsed.items[0].id).assertEqual('90071992547409933');
      const repo: UxUserSearchRepository = new UxUserSearchRepository(); const vm: SearchViewModel = new SearchViewModel(repo);
      await vm.selectKind(SearchKind.USERS); const old: TestPendingResult<PageResult<WeiboUser>> = repo.users.defer();
      const pending: Promise<void> = vm.search('fixture'); vm.updateQuery(''); old.finish(uxUserPage('stale')); await pending;
      expect(vm.users.length).assertEqual(0); expect(vm.state).assertEqual(LoadState.IDLE);
      repo.users.enqueue(uxUserPage('fresh')); await vm.search('fixture'); expect(vm.users[0].id).assertEqual('fresh');
      repo.users.enqueue(uxUserPage('fresh')); await vm.loadMore(); expect(vm.hasMore).assertFalse();
    });
    it('user_keys_reject_removed_items_and_resolve_reordered_users', 0, (): void => {
      const first: WeiboUser = new WeiboUser(); first.id = 'a'; const second: WeiboUser = new WeiboUser(); second.id = 'b';
      expect(ListItemKeys.userAtKey([second, first], 0, 'a')?.id).assertEqual('a');
      expect(ListItemKeys.userAtKey([], 0, 'removed')).assertUndefined();
    });
    it('search_matches_all_tokens_across_author_text_and_media', 0, (): void => {
      const post: WeiboPost = new WeiboPost(); post.user.name = 'NBA News'; post.text = 'Finals tonight';
      expect(SearchPostMatcher.matches(post, 'nba finals')).assertTrue(); expect(SearchPostMatcher.matches(post, 'NBA football')).assertFalse();
    });
    it('draft_is_scoped_to_account_and_restores_text', 0, (): void => {
      const store: UxMemoryDrafts = new UxMemoryDrafts();
      const editor: ComposeViewModel = new ComposeViewModel(new UxComposeRepository(), store);
      editor.restoreDraft('a'); editor.text = 'unfinished'; expect(editor.saveDraft()).assertTrue();
      const restored: ComposeViewModel = new ComposeViewModel(new UxComposeRepository(), store);
      restored.restoreDraft('b'); expect(restored.text).assertEqual('');
      restored.restoreDraft('a'); expect(restored.text).assertEqual('unfinished');
    });
    it('save_or_discard_failure_preserves_editor', 0, (): void => {
      const store: UxMemoryDrafts = new UxMemoryDrafts();
      const editor: ComposeViewModel = new ComposeViewModel(new UxComposeRepository(), store);
      editor.restoreDraft('a'); editor.text = 'keep'; store.fail = true;
      expect(editor.saveDraft()).assertFalse(); expect(editor.discardDraft()).assertFalse();
      expect(editor.text).assertEqual('keep'); expect(editor.draftProblem).assertTrue();
    });
    it('discard_clears_only_owner_draft', 0, (): void => {
      const store: UxMemoryDrafts = new UxMemoryDrafts();
      store.save('b', 'other', []);
      const editor: ComposeViewModel = new ComposeViewModel(new UxComposeRepository(), store);
      editor.restoreDraft('a'); editor.text = 'discard'; editor.saveDraft();
      expect(editor.discardDraft()).assertTrue(); expect(editor.hasDraft()).assertFalse();
      expect(store.load('b').text).assertEqual('other'); expect(store.load('a').text).assertEqual('');
    });
    it('favorites_deduplicate_and_preserve_order', 0, async (): Promise<void> => {
      const repo: UxFavoritesRepository = new UxFavoritesRepository(); const vm: FavoritesViewModel = new FavoritesViewModel(repo);
      repo.pages.enqueue(uxPage(['2','1'], true)); await vm.load('a');
      repo.pages.enqueue(uxPage(['1','3'])); await vm.loadMore();
      expect(vm.posts.map((post: WeiboPost): string => post.id).join(',')).assertEqual('2,1,3');
      expect(repo.requests.join(',')).assertEqual('1,2');
    });
    it('favorites_pagination_failure_retains_list_and_retries_page', 0, async (): Promise<void> => {
      const repo: UxFavoritesRepository = new UxFavoritesRepository(); const vm: FavoritesViewModel = new FavoritesViewModel(repo);
      repo.pages.enqueue(uxPage(['1'], true)); await vm.load('a');
      repo.pages.enqueue(Result.fail<PageResult<WeiboPost>>('offline')); await vm.loadMore();
      expect(vm.posts.length).assertEqual(1); expect(vm.loadMoreFailed).assertTrue();
      repo.pages.enqueue(uxPage(['2'])); await vm.loadMore(); expect(repo.requests.join(',')).assertEqual('1,2,2');
    });
    it('favorites_reject_old_account_and_hidden_page_responses', 0, async (): Promise<void> => {
      const repo: UxFavoritesRepository = new UxFavoritesRepository(); const vm: FavoritesViewModel = new FavoritesViewModel(repo);
      const old: TestPendingResult<PageResult<WeiboPost>> = repo.pages.defer(); const pending: Promise<void> = vm.load('a');
      repo.pages.enqueue(uxPage(['b'])); await vm.load('b'); old.finish(uxPage(['a'])); await pending;
      expect(vm.posts[0].id).assertEqual('b');
      const hidden: TestPendingResult<PageResult<WeiboPost>> = repo.pages.defer(); const refresh: Promise<void> = vm.load('b');
      vm.invalidate(); hidden.finish(uxPage(['late'])); await refresh; expect(vm.posts[0].id).assertEqual('b');
    });
    it('favorites_preserves_failure_classification_and_clears_refresh_state', 0, async (): Promise<void> => {
      const repo: UxFavoritesRepository = new UxFavoritesRepository(); const vm: FavoritesViewModel = new FavoritesViewModel(repo);
      repo.pages.enqueue(Result.fail<PageResult<WeiboPost>>('', false, ApiFailureKind.HTTP_STATUS, 432));
      await vm.load('a');
      expect((vm.errorMessage as Resource).id).assertEqual($r('app.string.failure_http').id);
      expect(vm.state).assertEqual(LoadState.ERROR); expect(vm.refreshing).assertFalse();
      repo.pages.enqueue(uxPage(['1'], true)); await vm.load('a');
      repo.pages.enqueue(Result.fail<PageResult<WeiboPost>>('', false, ApiFailureKind.NETWORK));
      await vm.loadMore();
      expect((vm.loadMoreErrorMessage as Resource).id).assertEqual($r('app.string.failure_network').id);
      expect(vm.loadingMore).assertFalse(); expect(vm.posts[0].id).assertEqual('1');
      repo.pages.enqueue(Result.fail<PageResult<WeiboPost>>('', false, ApiFailureKind.RATE_LIMITED));
      await vm.load('a');
      expect((vm.errorMessage as Resource).id).assertEqual($r('app.string.error_rate_limited').id);
      expect(vm.refreshing).assertFalse(); expect(vm.loadMoreErrorMessage).assertEqual('');
      repo.pages.enqueue(Result.fail<PageResult<WeiboPost>>('', false, ApiFailureKind.NO_COOKIE));
      await vm.load('a'); expect(vm.authRequired).assertTrue();
      expect((vm.errorMessage as Resource).id).assertEqual($r('app.string.error_login_expired').id);
    });
    it('favorites_empty_and_error_are_distinct', 0, async (): Promise<void> => {
      const repo: UxFavoritesRepository = new UxFavoritesRepository(); const vm: FavoritesViewModel = new FavoritesViewModel(repo);
      repo.pages.enqueue(uxPage([])); await vm.load('a'); expect(vm.state).assertEqual(LoadState.EMPTY);
      repo.pages.enqueue(Result.fail<PageResult<WeiboPost>>('login', true, ApiFailureKind.AUTH_EXPIRED));
      await vm.load('a'); expect(vm.state).assertEqual(LoadState.ERROR); expect(vm.authRequired).assertTrue();
    });
    it('history_deduplicates_trims_caps_and_moves_latest_to_front', 0, (): void => {
      const storage: UxHistoryStorage = new UxHistoryStorage(); const history: SearchHistoryStore = new SearchHistoryStore(storage);
      history.setAccount('a'); for (let index: number = 0; index < 25; index++) { history.add('word' + index); }
      history.add(' word10 '); expect(history.items.length).assertEqual(20); expect(history.items[0]).assertEqual('word10');
      history.add('  '); expect(history.items.length).assertEqual(20);
    });
    it('history_clear_confirmation_expires_on_change_or_account_switch', 0, (): void => {
      const history = new SearchHistoryStore(new UxHistoryStorage());
      history.setAccount('a');
      history.add('first');
      const beforeChange = history.version;
      history.add('second');
      history.clear(beforeChange);
      expect(history.items.length).assertEqual(2);
      const beforeSwitch = history.version;
      history.setAccount('b');
      history.add('third');
      history.clear(beforeSwitch);
      expect(history.items[0]).assertEqual('third');
      history.setAccount('a');
      history.clear(beforeSwitch);
      expect(history.items.length).assertEqual(2);
      history.clear(history.version);
      expect(history.items.length).assertEqual(0);
    });
    it('history_account_switch_and_clear_are_isolated', 0, (): void => {
      const history: SearchHistoryStore = new SearchHistoryStore(new UxHistoryStorage());
      history.setAccount('a'); history.add('private-a'); history.setAccount('b'); expect(history.items.length).assertEqual(0);
      history.add('private-b'); history.clear(); history.setAccount('a'); expect(history.items[0]).assertEqual('private-a');
      history.remove('private-a'); expect(history.items.length).assertEqual(0);
    });
    it('failure_preserves_reason_in_result_but_presents_localized_copy', 0, (): void => {
      const rejected = Result.fail<boolean>('specific rejection', false, ApiFailureKind.API_REJECTED);
      const forbidden = Result.fail<boolean>('post deleted', false, ApiFailureKind.HTTP_STATUS, 403);
      expect(rejected.message).assertEqual('specific rejection');
      expect(forbidden.message).assertEqual('post deleted');
      expect((FailurePresentation.message(rejected) as Resource).id).assertEqual($r('app.string.failure_rejected').id);
      expect((FailurePresentation.message(forbidden) as Resource).id).assertEqual($r('app.string.failure_http').id);
      expect((FailurePresentation.message(Result.fail<boolean>('', false, ApiFailureKind.HTTP_STATUS, 503)) as Resource).id)
        .assertEqual($r('app.string.failure_http').id);
      expect((FailurePresentation.message(Result.fail<boolean>('', true, ApiFailureKind.AUTH_EXPIRED)) as Resource).id)
        .assertEqual($r('app.string.error_login_expired').id);
      expect((FailurePresentation.message(Result.fail<boolean>('', false, ApiFailureKind.RATE_LIMITED)) as Resource).id)
        .assertEqual($r('app.string.error_rate_limited').id);
      expect((FailurePresentation.message(Result.fail<boolean>('', false, ApiFailureKind.PARSE)) as Resource).id)
        .assertEqual($r('app.string.failure_parse').id);
      expect((FailurePresentation.message(Result.fail<boolean>('', false, ApiFailureKind.NETWORK)) as Resource).id)
        .assertEqual($r('app.string.failure_network').id);
    });
  });
}
