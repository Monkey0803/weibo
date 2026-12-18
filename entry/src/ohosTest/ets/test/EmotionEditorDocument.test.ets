import { describe, expect, it } from '@ohos/hypium';
import { ComposeAssistItem } from '../../../main/ets/model/ComposeAssistModels';
import { EmotionEditorDocument, EmotionEditorHistory, EmotionEditorSnapshot } from '../../../main/ets/service/EmotionEditorDocument';
import { EmotionEditorImagePolicy } from '../../../main/ets/service/EmotionEditorImagePolicy';
import { EmotionEditorLimits } from '../../../main/ets/common/constants/EmotionEditorLimits';
import { ComposeTextEditing } from '../../../main/ets/service/ComposeTextEditing';

const EDITOR_TEST_ITEMS: ComposeAssistItem[] = [
  new ComposeAssistItem('[浪]', '[浪]', '[浪]', 'https://h5.sinaimg.cn/lang.png'),
  new ComposeAssistItem('[千古玦尘]', '[千古玦尘]', '[千古玦尘]', 'https://h5.sinaimg.cn/qgjc.png')
];

export default function emotionEditorDocumentTest(): void {
  describe('EmotionEditorDocument', (): void => {
    it('backs_off_when_failure_budget_is_full_without_restarting_old_failures', 0, (): void => {
      const policy: EmotionEditorImagePolicy = new EmotionEditorImagePolicy();
      for (let index: number = 0; index < 513; index++) { policy.failed(index.toString(), 100); }
      expect(policy.beginPass(101)).assertFalse();
      expect(policy.allowed('0', 101)).assertFalse();
      expect(policy.allowed('512', 101)).assertFalse();
      expect(policy.beginPass(60100)).assertTrue();
      expect(policy.allowed('0', 60100)).assertTrue();
      expect(policy.allowed('512', 60100)).assertTrue();
    });
    it('releases_a_successful_url_without_changing_other_failure_cooldowns', 0, (): void => {
      const policy: EmotionEditorImagePolicy = new EmotionEditorImagePolicy();
      policy.failed('one', 100); policy.failed('two', 100); policy.succeeded('one');
      expect(policy.allowed('one', 200)).assertTrue();
      expect(policy.allowed('two', 200)).assertFalse();
      policy.clear(); expect(policy.allowed('two', 200)).assertTrue();
    });
    it('roundtrips_text_and_maps_atomic_images_to_utf16_offsets', 0, (): void => {
      const text: string = '前[浪][千古玦尘]后';
      const doc: EmotionEditorDocument = EmotionEditorDocument.parse(text, EDITOR_TEST_ITEMS);
      expect(doc.text).assertEqual(text);
      expect(doc.visualLength()).assertEqual(4);
      expect(doc.toText(2)).assertEqual(4);
      expect(doc.toText(3)).assertEqual(10);
      expect(doc.toVisual(4)).assertEqual(2);
      expect(doc.toVisual(6)).assertEqual(2);
      expect(doc.toVisual(6, true)).assertEqual(3);
    });
    it('keeps_unknown_and_partial_markers_as_editable_text', 0, (): void => {
      const text: string = '[未知][千古';
      const doc: EmotionEditorDocument = EmotionEditorDocument.parse(text, EDITOR_TEST_ITEMS);
      expect(doc.visualLength()).assertEqual(text.length);
      expect(doc.toText(3)).assertEqual(3);
    });
    it('keeps_surrogate_pairs_and_newlines_in_the_utf16_domain', 0, (): void => {
      const doc: EmotionEditorDocument = EmotionEditorDocument.parse('😀\n[浪]a', EDITOR_TEST_ITEMS);
      expect(doc.visualLength()).assertEqual(5);
      expect(doc.toText(4)).assertEqual(6);
      expect(doc.toVisual(6)).assertEqual(4);
      expect(ComposeTextEditing.boundary(doc.text, 1, false)).assertEqual(0);
      expect(ComposeTextEditing.boundary(doc.text, 1, true)).assertEqual(2);
    });
    it('replaces_a_selection_across_images_with_plain_text', 0, (): void => {
      const doc: EmotionEditorDocument = EmotionEditorDocument.parse('a[浪][千古玦尘]b', EDITOR_TEST_ITEMS);
      const edit = ComposeTextEditing.insert(doc.text, doc.toText(1), doc.toText(3), '替换');
      expect(edit.text).assertEqual('a替换b');
      expect(edit.caret).assertEqual(3);
    });
    it('deletes_one_visual_image_as_a_complete_marker', 0, (): void => {
      const doc: EmotionEditorDocument = EmotionEditorDocument.parse('a[浪]b', EDITOR_TEST_ITEMS);
      const edit = ComposeTextEditing.insert(doc.text, doc.toText(1), doc.toText(2), '');
      expect(edit.text).assertEqual('ab');
    });
    it('counts_markers_by_persisted_text_length_at_the_limit', 0, (): void => {
      const text: string = 'a'.repeat(1997);
      expect(ComposeTextEditing.insert(text, text.length, text.length, '[浪]').accepted).assertTrue();
      expect(ComposeTextEditing.insert(text + 'a', text.length + 1, text.length + 1, '[浪]').accepted).assertFalse();
    });
    it('restores_selection_and_text_for_undo_and_redo', 0, (): void => {
      const history: EmotionEditorHistory = new EmotionEditorHistory();
      const before: EmotionEditorSnapshot = new EmotionEditorSnapshot('a[浪]b', 1, 4);
      const after: EmotionEditorSnapshot = new EmotionEditorSnapshot('ab', 1);
      history.record(before, after);
      const undone: EmotionEditorSnapshot | undefined = history.undo(after);
      expect(undone?.text).assertEqual(before.text);
      expect(undone?.end).assertEqual(4);
      expect(history.redo(before)?.text).assertEqual('ab');
    });
    it('clears_redo_after_new_edit_and_all_history_on_account_replacement', 0, (): void => {
      const history: EmotionEditorHistory = new EmotionEditorHistory();
      const first: EmotionEditorSnapshot = new EmotionEditorSnapshot('a', 1);
      const second: EmotionEditorSnapshot = new EmotionEditorSnapshot('ab', 2);
      history.record(first, second); history.undo(second);
      history.record(first, new EmotionEditorSnapshot('ac', 2));
      expect(history.redo(first) === undefined).assertTrue();
      history.clear(); expect(history.undo(second) === undefined).assertTrue();
    });
    it('bounds_retained_history_for_long_editing_sessions', 0, (): void => {
      const history: EmotionEditorHistory = new EmotionEditorHistory();
      for (let index: number = 0; index < 130; index++) {
        history.record(new EmotionEditorSnapshot(index.toString(), 0), new EmotionEditorSnapshot((index + 1).toString(), 0));
      }
      let current: EmotionEditorSnapshot = new EmotionEditorSnapshot('130', 0);
      for (let index: number = 129; index >= 30; index--) {
        current = history.undo(current) ?? current;
        expect(current.text).assertEqual(index.toString());
        if (index === 80) {
          const redone: EmotionEditorSnapshot = history.redo(current) ?? current;
          expect(redone.text).assertEqual('81');
          current = history.undo(redone) ?? redone;
          expect(current.text).assertEqual('80');
        }
      }
      expect(history.undo(current) === undefined).assertTrue();
      for (let index: number = 31; index <= 130; index++) {
        current = history.redo(current) ?? current;
        expect(current.text).assertEqual(index.toString());
      }
      expect(history.redo(current) === undefined).assertTrue();
    });
    it('undoes_an_oversized_paste_without_retaining_it_for_redo', 0, (): void => {
      const history: EmotionEditorHistory = new EmotionEditorHistory();
      const initial: EmotionEditorSnapshot = new EmotionEditorSnapshot('a', 1);
      const before: EmotionEditorSnapshot = new EmotionEditorSnapshot('ab', 1, 2);
      const oversized: string = '😀'.repeat(EmotionEditorLimits.HISTORY_TEXT_UNITS / 2 + 1);
      const after: EmotionEditorSnapshot = new EmotionEditorSnapshot(oversized, oversized.length);
      history.record(initial, before);
      history.record(before, after);
      const previous: EmotionEditorSnapshot = history.undo(after) ?? after;
      expect(previous.text).assertEqual('ab');
      expect(previous.start).assertEqual(1);
      expect(previous.end).assertEqual(2);
      expect(history.redo(previous) === undefined).assertTrue();
      expect(history.undo(previous)?.text).assertEqual('a');
    });
    it('shares_the_utf16_budget_between_undo_and_redo', 0, (): void => {
      const history: EmotionEditorHistory = new EmotionEditorHistory();
      const half: number = EmotionEditorLimits.HISTORY_TEXT_UNITS / 2;
      const initial: EmotionEditorSnapshot = new EmotionEditorSnapshot('a'.repeat(half), 0);
      const before: EmotionEditorSnapshot = new EmotionEditorSnapshot('b'.repeat(half), 0);
      const after: EmotionEditorSnapshot = new EmotionEditorSnapshot('c'.repeat(half) + 'c', 0);
      history.record(initial, before);
      history.record(before, after);
      const previous: EmotionEditorSnapshot = history.undo(after) ?? after;
      expect(previous.text).assertEqual(before.text);
      expect(history.undo(previous) === undefined).assertTrue();
      expect(history.redo(previous)?.text).assertEqual(after.text);
      expect(history.undo(after)?.text).assertEqual(before.text);
    });
  });
}
