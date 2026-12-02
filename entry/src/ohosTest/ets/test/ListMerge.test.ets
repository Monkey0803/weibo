import { describe, expect, it } from '@ohos/hypium';
import { ListMerge } from '../../../main/ets/service/ListMerge';
import { DirectMessageConversation } from '../../../main/ets/model/DirectMessageModels';

class MergeTestItem {
  readonly id: string;
  readonly value: string;
  constructor(id: string, value: string = '') {
    this.id = id;
    this.value = value;
  }
}

function mergeTestKey(item: MergeTestItem): string { return item.id; }
function mergeTestIds(items: MergeTestItem[]): string {
  return items.map((item: MergeTestItem): string => item.id).join(',');
}

export default function listMergeTest(): void {
  describe('ListMerge', () => {
    it('append_preserves_existing_duplicates_and_order', 0, (): void => {
      const first: MergeTestItem = new MergeTestItem('a', 'first');
      const second: MergeTestItem = new MergeTestItem('a', 'second');
      const current: MergeTestItem[] = [first, second];
      const result: MergeTestItem[] = ListMerge.appendUnique<MergeTestItem>(current,
        [new MergeTestItem('a', 'incoming'), new MergeTestItem('b')], mergeTestKey);
      expect(mergeTestIds(result)).assertEqual('a,a,b');
      expect(result[0] === first).assertTrue();
      expect(result[1] === second).assertTrue();
    });

    it('append_retains_old_object_and_first_new_occurrence', 0, (): void => {
      const old: MergeTestItem = new MergeTestItem('a', 'old');
      const firstNew: MergeTestItem = new MergeTestItem('b', 'new-first');
      const result: MergeTestItem[] = ListMerge.appendUnique<MergeTestItem>([old],
        [new MergeTestItem('a', 'updated'), firstNew, new MergeTestItem('b', 'new-second')], mergeTestKey);
      expect(result.length).assertEqual(2);
      expect(result[0] === old).assertTrue();
      expect(result[1] === firstNew).assertTrue();
      expect(old.value).assertEqual('old');
    });

    it('append_does_not_mutate_inputs_and_always_returns_a_new_array', 0, (): void => {
      const item: MergeTestItem = new MergeTestItem('a');
      const current: MergeTestItem[] = [item];
      const incoming: MergeTestItem[] = [item];
      const result: MergeTestItem[] = ListMerge.appendUnique<MergeTestItem>(current, incoming, mergeTestKey);
      expect(result === current).assertFalse();
      expect(result === incoming).assertFalse();
      result.push(new MergeTestItem('b'));
      expect(current.length).assertEqual(1);
      expect(incoming.length).assertEqual(1);
    });

    it('empty_inputs_have_no_special_filtering_or_aliasing', 0, (): void => {
      const empty: MergeTestItem[] = [];
      expect(ListMerge.appendUnique<MergeTestItem>(empty, [], mergeTestKey) === empty).assertFalse();
      const incoming: MergeTestItem[] = [new MergeTestItem('b'), new MergeTestItem('a')];
      const result: MergeTestItem[] = ListMerge.appendUnique<MergeTestItem>([], incoming, mergeTestKey);
      expect(mergeTestIds(result)).assertEqual('b,a');
      expect(result === incoming).assertFalse();
    });

    it('keys_remain_exact_strings_including_empty_case_and_large_ids', 0, (): void => {
      const result: MergeTestItem[] = ListMerge.appendUnique<MergeTestItem>([new MergeTestItem('')],
        [new MergeTestItem(''), new MergeTestItem('9007199254740992'), new MergeTestItem('9007199254740993'),
          new MergeTestItem('A'), new MergeTestItem('a'), new MergeTestItem(' a')], mergeTestKey);
      expect(mergeTestIds(result)).assertEqual(',9007199254740992,9007199254740993,A,a, a');
    });

    it('concat_deduplicates_both_inputs_and_retains_first_reference', 0, (): void => {
      const first: MergeTestItem = new MergeTestItem('a', 'first');
      const second: MergeTestItem = new MergeTestItem('b', 'second');
      const result: MergeTestItem[] = ListMerge.concatUnique<MergeTestItem>([first, new MergeTestItem('a')],
        [new MergeTestItem('a'), second, new MergeTestItem('b')], mergeTestKey);
      expect(mergeTestIds(result)).assertEqual('a,b');
      expect(result[0] === first).assertTrue();
      expect(result[1] === second).assertTrue();
    });

    it('concat_preserves_history_prepend_and_send_append_priority', 0, (): void => {
      const overlapOld: MergeTestItem = new MergeTestItem('m2', 'history');
      const overlapCurrent: MergeTestItem = new MergeTestItem('m2', 'current');
      const history: MergeTestItem[] = [new MergeTestItem('m1'), overlapOld];
      const current: MergeTestItem[] = [overlapCurrent, new MergeTestItem('m3')];
      const prepended: MergeTestItem[] = ListMerge.concatUnique<MergeTestItem>(history, current, mergeTestKey);
      expect(mergeTestIds(prepended)).assertEqual('m1,m2,m3');
      expect(prepended[1] === overlapOld).assertTrue();
      const appended: MergeTestItem[] = ListMerge.concatUnique<MergeTestItem>(current,
        [new MergeTestItem('m2', 'server'), new MergeTestItem('m4')], mergeTestKey);
      expect(mergeTestIds(appended)).assertEqual('m2,m3,m4');
      expect(appended[0] === overlapCurrent).assertTrue();
      expect(history.length).assertEqual(2);
      expect(current.length).assertEqual(2);
    });

    it('concat_with_empty_side_still_deduplicates_the_other_side', 0, (): void => {
      const duplicates: MergeTestItem[] = [new MergeTestItem('a'), new MergeTestItem('a')];
      expect(ListMerge.concatUnique<MergeTestItem>(duplicates, [], mergeTestKey).length).assertEqual(1);
      expect(ListMerge.concatUnique<MergeTestItem>([], duplicates, mergeTestKey).length).assertEqual(1);
      expect(ListMerge.concatUnique<MergeTestItem>([], [], mergeTestKey).length).assertEqual(0);
    });

    it('conversation_identity_uses_user_id_instead_of_last_message_id', 0, (): void => {
      const old: DirectMessageConversation = new DirectMessageConversation();
      old.user.id = 'user-a';
      old.lastMessage.id = 'old-message';
      const updated: DirectMessageConversation = new DirectMessageConversation();
      updated.user.id = 'user-a';
      updated.lastMessage.id = 'new-message';
      const other: DirectMessageConversation = new DirectMessageConversation();
      other.user.id = 'user-b';
      other.lastMessage.id = 'old-message';
      const result: DirectMessageConversation[] = ListMerge.appendUnique<DirectMessageConversation>([old],
        [updated, other], (item: DirectMessageConversation): string => item.user.id);
      expect(result.length).assertEqual(2);
      expect(result[0] === old).assertTrue();
      expect(result[1] === other).assertTrue();
    });
  });
}
