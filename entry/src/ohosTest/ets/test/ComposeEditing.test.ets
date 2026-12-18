import { systemShare } from '@kit.ShareKit';
import { Want } from '@kit.AbilityKit';
import { ShortcutRequest } from '../../../main/ets/service/ShortcutRequest';
import { RouterConstants } from '../../../main/ets/common/constants/RouterConstants';
import { ShareInbox, SharedRecordReader } from '../../../main/ets/service/ShareInbox';
import { uniformTypeDescriptor } from '@kit.ArkData';
import { describe, expect, it } from '@ohos/hypium';
import { ComposeTextEditing, ComposeTextEdit } from '../../../main/ets/service/ComposeTextEditing';
import { ComposeAssistParser } from '../../../main/ets/service/ComposeAssistParser';
import { ComposeAssistKind, ComposeAssistItem, ComposeAssistPage } from '../../../main/ets/model/ComposeAssistModels';
import { ComposeAssistRepository, ComposeAssistViewModel } from '../../../main/ets/viewmodel/ComposeAssistViewModel';
import { ComposeEmotionCache, ComposeEmotionRecord, ComposeEmotionStorage } from '../../../main/ets/service/ComposeEmotionCache';
import { ComposePostRepository, ComposeViewModel } from '../../../main/ets/viewmodel/ComposeViewModel';
import { ComposeDraft, ComposeDraftStorage } from '../../../main/ets/model/ComposeDraft';
import { ComposeMediaAttachment } from '../../../main/ets/model/ComposeMediaModels';
import { ApiFailureKind, PageResult, Result, WeiboUser, WeiboPost } from '../../../main/ets/model/WeiboModels';
import { TestResultQueue, TestPendingResult } from './TestResultQueue';
import { WeiboSession } from '../../../main/ets/service/WeiboSession';

class EditingEmotionStorage implements ComposeEmotionStorage {
  record: ComposeEmotionRecord = new ComposeEmotionRecord();
  writes: number = 0;
  failRead: boolean = false;
  read(_accountId: string): ComposeEmotionRecord { if (this.failRead) { throw new Error('cache damaged'); } return this.record; }
  write(record: ComposeEmotionRecord): void { this.record = record; this.writes++; }
}
class EditingAssistRepository implements ComposeAssistRepository {
  emotions: TestResultQueue<ComposeAssistPage> = new TestResultQueue<ComposeAssistPage>();
  users: TestResultQueue<PageResult<WeiboUser>> = new TestResultQueue<PageResult<WeiboUser>>();
  topics: TestResultQueue<ComposeAssistPage> = new TestResultQueue<ComposeAssistPage>();
  userPages: number[] = [];
  topicPages: number[] = [];
  async searchUsers(_keyword: string, page: number): Promise<Result<PageResult<WeiboUser>>> { this.userPages.push(page); return this.users.next(); }
  async searchComposeTopics(_keyword: string, page: number): Promise<Result<ComposeAssistPage>> { this.topicPages.push(page); return this.topics.next(); }
  async composeEmotions(): Promise<Result<ComposeAssistPage>> { return this.emotions.next(); }
}
class EditingDrafts implements ComposeDraftStorage {
  draft: ComposeDraft = new ComposeDraft();
  load(_accountId: string): ComposeDraft { return this.draft; }
  save(_accountId: string, text: string, attachments: ComposeMediaAttachment[]): boolean {
    this.draft.text = text; this.draft.attachments = attachments.slice(); return true;
  }
  clear(_accountId: string): boolean { return true; }
}
class EditingPostRepository implements ComposePostRepository {
  pictureIds: string[] = [];
  async uploadPicture(_path: string, name: string, _type: string): Promise<Result<string>> { return Result.ok<string>(name); }
  async publish(_text: string, pictureIds: string[]): Promise<Result<WeiboPost>> {
    this.pictureIds = pictureIds; return Result.fail<WeiboPost>('', false, ApiFailureKind.RESULT_UNKNOWN);
  }
}
function editingPicture(id: string): ComposeMediaAttachment { return new ComposeMediaAttachment(id, '/invalid/' + id, '', id, 'image/png'); }
function editingAssistItems(ids: string[]): ComposeAssistItem[] {
  return ids.map((id: string): ComposeAssistItem => new ComposeAssistItem(id, id, '#' + id + '#'));
}
function editingAssistUsers(ids: string[]): WeiboUser[] {
  return ids.map((id: string): WeiboUser => { const user: WeiboUser = new WeiboUser(); user.id = id; user.name = id; return user; });
}
function enqueueEditingPage(repo: EditingAssistRepository, kind: ComposeAssistKind, ids: string[], hasMore: boolean): void {
  if (kind === ComposeAssistKind.USERS) { repo.users.enqueue(Result.ok<PageResult<WeiboUser>>(new PageResult<WeiboUser>(editingAssistUsers(ids), '', hasMore))); }
  else { repo.topics.enqueue(Result.ok<ComposeAssistPage>(new ComposeAssistPage(editingAssistItems(ids), hasMore))); }
}
function enqueueEditingFailure(repo: EditingAssistRepository, kind: ComposeAssistKind): void {
  if (kind === ComposeAssistKind.USERS) { repo.users.enqueue(Result.fail<PageResult<WeiboUser>>('', false, ApiFailureKind.NETWORK)); }
  else { repo.topics.enqueue(Result.fail<ComposeAssistPage>('', false, ApiFailureKind.NETWORK)); }
}
async function checkEditingAutomaticPages(kind: ComposeAssistKind): Promise<void> {
  const repo: EditingAssistRepository = new EditingAssistRepository();
  const model: ComposeAssistViewModel = new ComposeAssistViewModel(new EditingEmotionStorage(), repo);
  model.open(kind); model.keyword = 'test';
  await model.loadMore();
  expect(repo.userPages.length + repo.topicPages.length).assertEqual(0);
  enqueueEditingPage(repo, kind, ['a', 'b'], true); await model.load();
  const userPending: TestPendingResult<PageResult<WeiboUser>> | undefined = kind === ComposeAssistKind.USERS ? repo.users.defer() : undefined;
  const topicPending: TestPendingResult<ComposeAssistPage> | undefined = kind === ComposeAssistKind.TOPICS ? repo.topics.defer() : undefined;
  const loading: Promise<void> = model.loadMore(); await model.loadMore();
  expect(model.loading).assertTrue();
  userPending?.finish(Result.ok<PageResult<WeiboUser>>(new PageResult<WeiboUser>(editingAssistUsers(['b', 'c']), '', true)));
  topicPending?.finish(Result.ok<ComposeAssistPage>(new ComposeAssistPage(editingAssistItems(['b', 'c']), true)));
  await loading;
  expect(model.items.map((item: ComposeAssistItem): string => item.id).join(',')).assertEqual('a,b,c');
  enqueueEditingPage(repo, kind, ['d'], false); await model.loadMore(); await model.loadMore();
  expect(model.hasMore).assertFalse();
  expect((kind === ComposeAssistKind.USERS ? repo.userPages : repo.topicPages).join(',')).assertEqual('1,2,3');
  model.close();
}
async function checkEditingFailedPageRetry(kind: ComposeAssistKind): Promise<void> {
  const repo: EditingAssistRepository = new EditingAssistRepository();
  const model: ComposeAssistViewModel = new ComposeAssistViewModel(new EditingEmotionStorage(), repo);
  model.open(kind); model.keyword = 'test';
  enqueueEditingPage(repo, kind, ['a'], true); await model.load();
  enqueueEditingFailure(repo, kind); await model.loadMore();
  expect(model.items.length).assertEqual(1); expect(model.error !== '').assertTrue();
  await model.loadMore();
  expect(repo.userPages.length + repo.topicPages.length).assertEqual(2);
  enqueueEditingPage(repo, kind, ['b'], true); await model.load();
  expect((kind === ComposeAssistKind.USERS ? repo.userPages : repo.topicPages).join(',')).assertEqual('1,2,2');
  enqueueEditingPage(repo, kind, ['a', 'b'], true); await model.loadMore(); await model.loadMore();
  expect(model.items.length).assertEqual(2); expect(model.hasMore).assertFalse();
  expect(repo.userPages.length + repo.topicPages.length).assertEqual(4);
  model.close();
}
class DeferredShareReader extends SharedRecordReader {
  pending: ((records: systemShare.SharedRecord[]) => void)[] = [];
  read(_want: Want): Promise<systemShare.SharedRecord[]> {
    return new Promise<systemShare.SharedRecord[]>((resolve: (records: systemShare.SharedRecord[]) => void): void => {
      this.pending.push(resolve);
    });
  }
}

export default function composeEditingTest(): void {
  describe('ComposeEditing', (): void => {
    it('external_shortcuts_only_accept_known_destinations', 0, (): void => {
      const request = new ShortcutRequest();
      request.receive({ parameters: { weilanShortcut: '../compose' } });
      expect(request.destination).assertEqual('');
      request.receive({ parameters: { weilanShortcut: 'reading' } });
      expect(request.destination).assertEqual(RouterConstants.PAGE_SETTINGS_PRIVACY);
      request.receive({ parameters: { weilanShortcut: 'trends' } });
      expect(request.destination).assertEqual(RouterConstants.PAGE_HOT_SEARCH);
    });
    it('late_share_cannot_replace_a_newer_share_or_restore_a_dismissed_prompt', 0, async (): Promise<void> => {
      const reader = new DeferredShareReader();
      const inbox = new ShareInbox(reader);
      const intent: Want = { action: 'ohos.want.action.sendData' };
      const plain = uniformTypeDescriptor.UniformDataType.PLAIN_TEXT;
      const first = inbox.receive(intent);
      const second = inbox.receive(intent);
      reader.pending[1]([{ utd: plain, content: 'second' }]);
      await second;
      reader.pending[0]([]);
      await first;
      expect(inbox.text).assertEqual('second');
      expect(inbox.rejected).assertFalse();
      const third = inbox.receive(intent);
      inbox.clear();
      reader.pending[2]([{ utd: plain, content: 'third' }]);
      await third;
      expect(inbox.text).assertEqual('');
      expect(inbox.rejected).assertFalse();
    });
    it('accepts_one_bounded_text_or_web_link_without_file_access', 0, (): void => {
      const plain = uniformTypeDescriptor.UniformDataType.PLAIN_TEXT;
      const link = uniformTypeDescriptor.UniformDataType.HYPERLINK;
      expect(ShareInbox.extract([{ utd: plain, content: ' hello ' }])).assertEqual('hello');
      expect(ShareInbox.extract([{ utd: link, content: 'https://example.com' }])).assertEqual('https://example.com');
      expect(ShareInbox.extract([{ utd: link, content: 'file:///example' }])).assertEqual('');
      expect(ShareInbox.extract([{ utd: plain, content: 'x'.repeat(2001) }])).assertEqual('');
      expect(ShareInbox.extract([{ utd: plain, content: 'a' }, { utd: plain, content: 'b' }])).assertEqual('');
    });
    it('topic_auto_pages_are_serial_deduplicated_and_stop_at_last_page', 0, async (): Promise<void> => { await checkEditingAutomaticPages(ComposeAssistKind.TOPICS); });
    it('user_auto_pages_are_serial_deduplicated_and_stop_at_last_page', 0, async (): Promise<void> => { await checkEditingAutomaticPages(ComposeAssistKind.USERS); });
    it('topic_failed_auto_page_keeps_items_and_retries_the_same_page', 0, async (): Promise<void> => { await checkEditingFailedPageRetry(ComposeAssistKind.TOPICS); });
    it('user_failed_auto_page_keeps_items_and_retries_the_same_page', 0, async (): Promise<void> => { await checkEditingFailedPageRetry(ComposeAssistKind.USERS); });
    it('auto_paging_rejects_closed_keyword_and_session_contexts', 0, async (): Promise<void> => {
      const repo: EditingAssistRepository = new EditingAssistRepository();
      const model: ComposeAssistViewModel = new ComposeAssistViewModel(new EditingEmotionStorage(), repo);
      model.open(ComposeAssistKind.TOPICS); model.keyword = 'old';
      enqueueEditingPage(repo, ComposeAssistKind.TOPICS, ['a'], true); await model.load();
      model.search('new'); await model.loadMore(); model.close(); await model.loadMore();
      expect(repo.topicPages.join(',')).assertEqual('1');
      model.open(ComposeAssistKind.TOPICS); model.keyword = 'test';
      enqueueEditingPage(repo, ComposeAssistKind.TOPICS, ['a'], true); await model.load();
      WeiboSession.invalidateRequests(); await model.loadMore(); expect(repo.topicPages.join(',')).assertEqual('1,1'); model.close();
    });
    it('automatic_pages_keep_the_existing_twenty_page_bound', 0, async (): Promise<void> => {
      const repo: EditingAssistRepository = new EditingAssistRepository();
      const model: ComposeAssistViewModel = new ComposeAssistViewModel(new EditingEmotionStorage(), repo);
      model.open(ComposeAssistKind.TOPICS); model.keyword = 'test';
      for (let page: number = 1; page <= 20; page++) {
        enqueueEditingPage(repo, ComposeAssistKind.TOPICS, [page.toString()], true);
        if (page === 1) { await model.load(); } else { await model.loadMore(); }
      }
      await model.loadMore(); expect(repo.topicPages.length).assertEqual(20); expect(model.hasMore).assertFalse(); model.close();
    });
    it('appends_shared_content_without_overwriting_a_draft_or_truncating_overflow', 0, (): void => {
      const model = new ComposeViewModel();
      model.text = '已有草稿';
      const edit = model.appendShare('分享内容');
      expect(edit.accepted).assertTrue();
      expect(model.text).assertEqual('已有草稿\n分享内容');
      expect(edit.caret).assertEqual(model.text.length);
      expect(model.appendShare('x'.repeat(2000)).accepted).assertFalse();
      expect(model.text).assertEqual(edit.text);
    });
    it('inserts_at_saved_selection_and_restores_caret', 0, (): void => {
      const edit: ComposeTextEdit = ComposeTextEditing.insert('你好世界', 1, 3, '@用户 ');
      expect(edit.text).assertEqual('你@用户 界'); expect(edit.caret).assertEqual(5);
    });
    it('rejects_overflow_without_truncating_text_or_emotion', 0, (): void => {
      const text: string = 'a'.repeat(1998);
      expect(ComposeTextEditing.insert(text, 1998, 1998, '[微笑]').accepted).assertFalse();
      expect(ComposeTextEditing.insert(text, 0, 2, '[微笑]').text.length).assertEqual(2000);
    });
    it('selection_does_not_split_surrogate_pairs', 0, (): void => {
      expect(ComposeTextEditing.insert('A😀B', 2, 2, 'x').text).assertEqual('Ax😀B');
      expect(ComposeTextEditing.insert('A😀B', 2, 3, 'x').text).assertEqual('AxB');
    });
    it('normalizes_reverse_selection_and_out_of_range_offsets', 0, (): void => {
      expect(ComposeTextEditing.insert('abc', 9, -1, 'x').text).assertEqual('x');
    });
    it('topic_parser_only_inserts_explicit_topics_and_deduplicates', 0, (): void => {
      const page: ComposeAssistPage = ComposeAssistParser.topics('{"ok":1,"data":{"cards":[{"card_group":[{"title_sub":"#鸿蒙#"},{"desc":"#鸿蒙#"},{"desc":"<a>bad</a>"}]}]}}');
      expect(page.items.length).assertEqual(1); expect(page.items[0].insertion).assertEqual('#鸿蒙#');
    });
    it('unknown_topic_cards_do_not_masquerade_as_empty_results', 0, (): void => {
      let threw: boolean = false;
      try { ComposeAssistParser.topics('{"ok":1,"data":{"cards":[{"desc":"unrecognized"}]}}'); } catch (_) { threw = true; }
      expect(threw).assertTrue();
      expect(ComposeAssistParser.topics('{"ok":1,"data":{"cards":[]}}').items.length).assertEqual(0);
    });
    it('emotion_parser_preserves_categories_and_rejects_untrusted_images', 0, (): void => {
      const page: ComposeAssistPage = ComposeAssistParser.emotions('{"微笑":{"source":"//h5.sinaimg.cn/m/emoticon/icon/default/a.png","group":"常用"},"坏":{"source":"https://evil.example/a.png","group":"default"},"不可选":{"source":"//h5.sinaimg.cn/a.png","group":"_"}}');
      expect(page.items.length).assertEqual(2); expect(page.items[0].category).assertEqual('常用');
      expect(page.items[0].selectable).assertTrue();
      expect(page.items[1].insertion).assertEqual('[不可选]'); expect(page.items[1].selectable).assertFalse();
      expect(ComposeAssistParser.emotionImage('http://face.t.sinajs.cn/a.png')).assertEqual('');
      expect(ComposeAssistParser.emotionImage('https://sinaimg.cn.evil.example/a.png')).assertEqual('');
    });
    it('invalid_directory_is_a_parse_failure_not_an_empty_success', 0, (): void => {
      let threw: boolean = false;
      try { ComposeAssistParser.emotions('{"ok":1,"data":{}}'); } catch (_) { threw = true; }
      expect(threw).assertTrue();
    });
    it('closed_panel_ignores_late_directory_response', 0, async (): Promise<void> => {
      const repo: EditingAssistRepository = new EditingAssistRepository();
      const storage: EditingEmotionStorage = new EditingEmotionStorage();
      const pending: TestPendingResult<ComposeAssistPage> = repo.emotions.defer();
      const model: ComposeAssistViewModel = new ComposeAssistViewModel(storage, repo);
      model.open(ComposeAssistKind.EMOTIONS); model.close();
      pending.finish(Result.ok<ComposeAssistPage>(new ComposeAssistPage([new ComposeAssistItem('[笑]', '[笑]', '[笑]')])));
      await Promise.resolve(); await Promise.resolve();
      expect(model.items.length).assertEqual(0); expect(storage.writes).assertEqual(0);
    });
    it('session_change_invalidates_response_and_loading_state', 0, async (): Promise<void> => {
      const repo: EditingAssistRepository = new EditingAssistRepository();
      const pending: TestPendingResult<ComposeAssistPage> = repo.topics.defer();
      const model: ComposeAssistViewModel = new ComposeAssistViewModel(new EditingEmotionStorage(), repo);
      model.open(ComposeAssistKind.TOPICS); model.keyword = 'old';
      const loading: Promise<void> = model.load(); WeiboSession.invalidateRequests();
      pending.finish(Result.ok<ComposeAssistPage>(new ComposeAssistPage([new ComposeAssistItem('old', 'old', '#old#')])));
      await loading;
      expect(model.items.length).assertEqual(0); expect(model.loading).assertFalse();
    });
    it('changed_keyword_ignores_old_search_response', 0, async (): Promise<void> => {
      const repo: EditingAssistRepository = new EditingAssistRepository();
      const pending: TestPendingResult<ComposeAssistPage> = repo.topics.defer();
      const model: ComposeAssistViewModel = new ComposeAssistViewModel(new EditingEmotionStorage(), repo);
      model.open(ComposeAssistKind.TOPICS); model.keyword = 'old'; const loading: Promise<void> = model.load();
      model.search('new'); model.close();
      pending.finish(Result.ok<ComposeAssistPage>(new ComposeAssistPage([new ComposeAssistItem('old', 'old', '#old#')])));
      await loading; expect(model.items.length).assertEqual(0);
    });
    it('paging_failure_keeps_existing_items_and_can_retry_same_page', 0, async (): Promise<void> => {
      const repo: EditingAssistRepository = new EditingAssistRepository();
      repo.topics.enqueue(Result.ok<ComposeAssistPage>(new ComposeAssistPage([new ComposeAssistItem('a', 'a', '#a#')], true)));
      repo.topics.enqueue(Result.fail<ComposeAssistPage>('', false, ApiFailureKind.NETWORK));
      repo.topics.enqueue(Result.ok<ComposeAssistPage>(new ComposeAssistPage([new ComposeAssistItem('a', 'a', '#a#'), new ComposeAssistItem('b', 'b', '#b#')])));
      const model: ComposeAssistViewModel = new ComposeAssistViewModel(new EditingEmotionStorage(), repo);
      model.open(ComposeAssistKind.TOPICS); model.keyword = 'a'; await model.load(); await model.load();
      expect(model.items.length).assertEqual(1); expect(model.error !== '').assertTrue();
      await model.load(); expect(model.items.length).assertEqual(2); model.close();
    });
    it('fresh_cache_avoids_network_and_filters_selected_category', 0, (): void => {
      const storage: EditingEmotionStorage = new EditingEmotionStorage(); storage.record.updatedAt = Date.now();
      storage.record.items = [new ComposeAssistItem('a', 'a', '[a]', '', 'one'), new ComposeAssistItem('b', 'b', '[b]', '', 'two')];
      const model: ComposeAssistViewModel = new ComposeAssistViewModel(storage, new EditingAssistRepository());
      model.open(ComposeAssistKind.EMOTIONS); expect(model.loading).assertFalse();
      expect(model.categories.length).assertEqual(2); model.category = 'two'; expect(model.visibleItems()[0].id).assertEqual('b'); model.close();
    });
    it('failed_directory_refresh_keeps_saved_items', 0, async (): Promise<void> => {
      const storage: EditingEmotionStorage = new EditingEmotionStorage();
      storage.record.updatedAt = Date.now(); storage.record.items = [new ComposeAssistItem('a', 'a', '[a]')];
      const repo: EditingAssistRepository = new EditingAssistRepository(); repo.emotions.enqueue(Result.fail<ComposeAssistPage>('', false, ApiFailureKind.NETWORK));
      const model: ComposeAssistViewModel = new ComposeAssistViewModel(storage, repo);
      model.open(ComposeAssistKind.EMOTIONS); await model.load();
      expect(model.items.length).assertEqual(1); expect(model.cached).assertTrue(); expect(model.error !== '').assertTrue(); model.close();
    });
    it('attachment_order_is_saved_restored_and_used_for_publish', 0, async (): Promise<void> => {
      const repository: EditingPostRepository = new EditingPostRepository(); const drafts: EditingDrafts = new EditingDrafts();
      const model: ComposeViewModel = new ComposeViewModel(repository, drafts); model.restoreDraft(''); model.text = '正文';
      model.addAttachments([editingPicture('one'), editingPicture('two'), editingPicture('three')]);
      expect(model.moveAttachment('two', -1)).assertTrue();
      expect(model.moveAttachment('two', -1)).assertFalse(); expect(model.moveAttachment('missing', 1)).assertFalse();
      drafts.save('', model.text, model.attachments);
      const restored: ComposeViewModel = new ComposeViewModel(repository, drafts); restored.restoreDraft('');
      expect(restored.attachments[0].id).assertEqual('two'); await restored.send();
      expect(repository.pictureIds.join(',')).assertEqual('two,one,three');
    });
    it('cache_decode_ignores_null_records_and_null_entries', 0, (): void => {
      expect(ComposeEmotionCache.decode('[null]').length).assertEqual(0);
      const records: ComposeEmotionRecord[] = ComposeEmotionCache.decode('[{"accountId":"a","updatedAt":1,"items":[null]}]');
      expect(records.length).assertEqual(1); expect(records[0].items.length).assertEqual(0);
      expect(ComposeEmotionCache.decode('{bad').length).assertEqual(0);
    });
    it('cache_decode_restores_legacy_visibility_and_round_trips_hidden_markers', 0, (): void => {
      const legacy: ComposeEmotionRecord[] = ComposeEmotionCache.decode(
        '[{"accountId":"a","updatedAt":1,"items":[{"id":"[旧]","title":"[旧]","insertion":"[旧]",' +
        '"category":"","imageUrl":"https://h5.sinaimg.cn/old.png"}]}]');
      expect(legacy[0].items[0].selectable).assertTrue();
      const record: ComposeEmotionRecord = new ComposeEmotionRecord();
      record.items = [new ComposeAssistItem('[旧]', '[旧]', '[旧]', 'https://h5.sinaimg.cn/old.png', '_', false)];
      const cached: ComposeEmotionRecord[] = ComposeEmotionCache.decode(JSON.stringify([record]));
      expect(cached[0].accountId).assertEqual('');
      expect(cached[0].items[0].selectable).assertFalse();
    });
    it('throwing_cache_read_recovers_to_network', 0, async (): Promise<void> => {
      const storage: EditingEmotionStorage = new EditingEmotionStorage(); storage.failRead = true;
      const repo: EditingAssistRepository = new EditingAssistRepository();
      const pending: TestPendingResult<ComposeAssistPage> = repo.emotions.defer();
      const model: ComposeAssistViewModel = new ComposeAssistViewModel(storage, repo);
      model.open(ComposeAssistKind.EMOTIONS); expect(model.loading).assertTrue(); model.close();
      pending.finish(Result.fail<ComposeAssistPage>('', false, ApiFailureKind.NETWORK)); await Promise.resolve();
    });
    it('user_page_deduplicates_ids_within_one_response', 0, async (): Promise<void> => {
      const repo: EditingAssistRepository = new EditingAssistRepository(); const user: WeiboUser = new WeiboUser();
      user.id = '1'; user.name = 'test';
      repo.users.enqueue(Result.ok<PageResult<WeiboUser>>(new PageResult<WeiboUser>([user, user])));
      const model: ComposeAssistViewModel = new ComposeAssistViewModel(new EditingEmotionStorage(), repo);
      model.open(ComposeAssistKind.USERS); model.keyword = 'test'; await model.load();
      expect(model.items.length).assertEqual(1); expect(model.items[0].insertion).assertEqual('@test '); model.close();
    });
    it('expired_search_session_exposes_relogin_action', 0, async (): Promise<void> => {
      const repo: EditingAssistRepository = new EditingAssistRepository();
      repo.users.enqueue(Result.fail<PageResult<WeiboUser>>('', true, ApiFailureKind.AUTH_EXPIRED));
      const model: ComposeAssistViewModel = new ComposeAssistViewModel(new EditingEmotionStorage(), repo);
      model.open(ComposeAssistKind.USERS); model.keyword = 'test'; await model.load();
      expect(model.requiresLogin).assertTrue(); expect(model.error !== '').assertTrue();
      model.close(); expect(model.requiresLogin).assertFalse();
    });
    it('published_draft_cleanup_blocks_all_edit_controls', 0, (): void => {
      const model: ComposeViewModel = new ComposeViewModel(new EditingPostRepository(), new EditingDrafts());
      model.addAttachments([editingPicture('a')]); model.text = 'sent'; model.draftCleanupPending = true;
      expect(model.canEdit()).assertFalse(); expect(model.canAddImages()).assertFalse();
      model.addAttachments([editingPicture('b')]); model.removeAttachment('a');
      expect(model.attachments.length).assertEqual(1); expect(model.insertText(0, 0, 'x').accepted).assertFalse();
    });
    it('sending_blocks_insertion_and_reordering', 0, (): void => {
      const model: ComposeViewModel = new ComposeViewModel(new EditingPostRepository(), new EditingDrafts());
      model.text = 'text'; model.addAttachments([editingPicture('a'), editingPicture('b')]); model.sending = true;
      expect(model.insertText(0, 0, 'x').accepted).assertFalse(); expect(model.moveAttachment('b', -1)).assertFalse();
      expect(model.text).assertEqual('text');
    });
  });
}
