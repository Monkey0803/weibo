import { describe, expect, it } from '@ohos/hypium';
import { ApiFailureKind, Result } from '../../../main/ets/model/WeiboModels';
import { WeiboWriteOperation, WriteOperationGuard } from '../../../main/ets/service/WriteOperationGuard';
import { WeiboHttpClient } from '../../../main/ets/service/WeiboHttpClient';
import { WeiboRepository } from '../../../main/ets/service/WeiboRepository';

class SafetyWriteClient extends WeiboHttpClient {
  writes: number = 0;
  response: Result<string> = Result.fail<string>('', false, ApiFailureKind.NETWORK);
  async post(_url: string, _body: string, _referer: string = ''): Promise<Result<string>> {
    this.writes++;
    return this.response;
  }
}

export default function writeOperationGuardTest(): void {
  describe('WriteOperationGuard', (): void => {
    it('logout_purge_prevents_a_pending_success_from_recreating_a_receipt', 0, async (): Promise<void> => {
      const guard: WriteOperationGuard = new WriteOperationGuard();
      const operation: WeiboWriteOperation = new WeiboWriteOperation('purged-A', 'publish', '', 'same');
      let finish: (result: Result<boolean>) => void = (_result: Result<boolean>): void => {};
      let current: boolean = true;
      let calls: number = 0;
      const pending: Promise<Result<boolean>> = guard.run<boolean>(operation,
        (): Promise<Result<boolean>> => new Promise<Result<boolean>>((resolve): void => { calls++; finish = resolve; }),
        (): boolean => current);
      guard.removeCompletedAccount('purged-A');
      current = false;
      finish(Result.ok<boolean>(true));
      await pending;
      current = true;
      await guard.run<boolean>(operation, async (): Promise<Result<boolean>> => { calls++; return Result.ok<boolean>(true); });
      expect(calls).assertEqual(2);
    });
    it('purging_one_account_keeps_another_accounts_late_receipt', 0, async (): Promise<void> => {
      const guard: WriteOperationGuard = new WriteOperationGuard();
      const operation: WeiboWriteOperation = new WeiboWriteOperation('keep-B', 'message', 'peer', 'same');
      let finish: (result: Result<boolean>) => void = (_result: Result<boolean>): void => {};
      const pending: Promise<Result<boolean>> = guard.run<boolean>(operation,
        (): Promise<Result<boolean>> => new Promise<Result<boolean>>((resolve): void => { finish = resolve; }), (): boolean => false);
      guard.removeCompletedAccount('purge-A');
      finish(Result.ok<boolean>(true));
      await pending;
      let calls: number = 0;
      expect((await guard.run<boolean>(operation, async (): Promise<Result<boolean>> => { calls++; return Result.ok<boolean>(true); })).success).assertTrue();
      expect(calls).assertEqual(0);
    });
    it('verified_handled_closes_uncertainty_without_sending_and_consumes_the_ticket', 0, async (): Promise<void> => {
      const guard: WriteOperationGuard = new WriteOperationGuard();
      const operation: WeiboWriteOperation = new WeiboWriteOperation('A', 'publish', '', 'old');
      await guard.run<boolean>(operation, async (): Promise<Result<boolean>> => Result.fail<boolean>('', false, ApiFailureKind.NETWORK));
      expect(guard.confirmHandled(operation.key, 0)).assertFalse();
      const ticket: number = guard.markVerified(operation.key, guard.attempt(operation.key));
      expect(guard.confirmHandled(operation.key, ticket)).assertTrue();
      expect(guard.confirmHandled(operation.key, ticket)).assertFalse();
      let calls: number = 0;
      expect((await guard.run<boolean>(new WeiboWriteOperation('A', 'publish', '', 'new'),
        async (): Promise<Result<boolean>> => { calls++; return Result.ok<boolean>(true); })).success).assertTrue();
      expect(calls).assertEqual(1);
    });
    it('uncertain_writes_block_duplicates_even_if_the_payload_changes', 0, async (): Promise<void> => {
      const guard: WriteOperationGuard = new WriteOperationGuard();
      let writes: number = 0;
      const send = async (): Promise<Result<boolean>> => {
        writes++;
        return Result.fail<boolean>('', false, ApiFailureKind.NETWORK);
      };
      const first: Result<boolean> = await guard.run<boolean>(new WeiboWriteOperation('A', 'publish', '', 'first'), send);
      const second: Result<boolean> = await guard.run<boolean>(new WeiboWriteOperation('A', 'publish', '', 'edited'), send);
      expect(writes).assertEqual(1);
      expect(second.failureKind).assertEqual(ApiFailureKind.RESULT_UNKNOWN);
      expect(second.writeKey).assertEqual(first.writeKey);
      expect(guard.confirmNotSent(first.writeKey, 0)).assertFalse();
      const ticket: number = guard.markVerified(first.writeKey, guard.attempt(first.writeKey));
      expect(guard.confirmNotSent(first.writeKey, ticket)).assertTrue();
      await guard.run<boolean>(new WeiboWriteOperation('A', 'publish', '', 'first'), send);
      expect(writes).assertEqual(2);
    });
    it('an_old_verification_cannot_unlock_a_later_uncertain_attempt', 0, async (): Promise<void> => {
      const guard: WriteOperationGuard = new WriteOperationGuard();
      const operation: WeiboWriteOperation = new WeiboWriteOperation('A', 'publish', '', 'once');
      const send = async (): Promise<Result<boolean>> => Result.fail<boolean>('', false, ApiFailureKind.NETWORK);
      await guard.run<boolean>(operation, send);
      const oldTicket: number = guard.markVerified(operation.key, guard.attempt(operation.key));
      expect(guard.confirmNotSent(operation.key, oldTicket)).assertTrue();
      await guard.run<boolean>(operation, send);
      const newTicket: number = guard.markVerified(operation.key, guard.attempt(operation.key));
      expect(guard.confirmNotSent(operation.key, oldTicket)).assertFalse();
      expect(guard.confirmNotSent(operation.key, newTicket)).assertTrue();
    });
    it('a_delayed_read_from_an_old_attempt_cannot_verify_a_new_attempt', 0, async (): Promise<void> => {
      const guard: WriteOperationGuard = new WriteOperationGuard();
      const operation: WeiboWriteOperation = new WeiboWriteOperation('A', 'comment', 'post', 'once');
      const send = async (): Promise<Result<boolean>> => Result.fail<boolean>('', false, ApiFailureKind.NETWORK);
      await guard.run<boolean>(operation, send);
      const oldAttempt: number = guard.attempt(operation.key);
      const ticket: number = guard.markVerified(operation.key, oldAttempt);
      expect(guard.confirmNotSent(operation.key, ticket)).assertTrue();
      await guard.run<boolean>(operation, send);
      expect(guard.markVerified(operation.key, oldAttempt)).assertEqual(0);
      expect(guard.confirmNotSent(operation.key, ticket)).assertFalse();
    });
    it('definitive_rejection_allows_retry_but_ambiguous_status_and_parse_failures_do_not', 0, async (): Promise<void> => {
      const guard: WriteOperationGuard = new WriteOperationGuard();
      const operation: WeiboWriteOperation = new WeiboWriteOperation('A', 'comment', 'p', 'text');
      await guard.run<boolean>(operation, async (): Promise<Result<boolean>> => Result.fail<boolean>('', false, ApiFailureKind.API_REJECTED));
      const retry: Result<boolean> = await guard.run<boolean>(operation, async (): Promise<Result<boolean>> => Result.ok<boolean>(true));
      expect(retry.success).assertTrue();
      expect(WriteOperationGuard.isUncertain(Result.fail<boolean>('', false, ApiFailureKind.HTTP_STATUS, 503))).assertTrue();
      expect(WriteOperationGuard.isUncertain(Result.fail<boolean>('', false, ApiFailureKind.PARSE))).assertTrue();
      expect(WriteOperationGuard.isUncertain(Result.fail<boolean>('', true, ApiFailureKind.AUTH_EXPIRED, 401))).assertFalse();
    });
    it('pending_writes_cannot_run_twice_and_another_account_is_independent', 0, async (): Promise<void> => {
      const guard: WriteOperationGuard = new WriteOperationGuard();
      let finish: (result: Result<boolean>) => void = (_result: Result<boolean>): void => {};
      const pending: Promise<Result<boolean>> = guard.run<boolean>(new WeiboWriteOperation('A', 'message', 'peer', 'one'),
        (): Promise<Result<boolean>> => new Promise<Result<boolean>>((resolve): void => { finish = resolve; }));
      let duplicateCalls: number = 0;
      await guard.run<boolean>(new WeiboWriteOperation('A', 'message', 'peer', 'two'), async (): Promise<Result<boolean>> => {
        duplicateCalls++; return Result.ok<boolean>(true);
      });
      expect(duplicateCalls).assertEqual(0);
      const other: Result<boolean> = await guard.run<boolean>(new WeiboWriteOperation('B', 'message', 'peer', 'one'),
        async (): Promise<Result<boolean>> => Result.ok<boolean>(true));
      expect(other.success).assertTrue();
      finish(Result.ok<boolean>(true));
      expect((await pending).success).assertTrue();
    });
    it('a_write_completed_after_account_change_cannot_update_the_current_account', 0, async (): Promise<void> => {
      const guard: WriteOperationGuard = new WriteOperationGuard();
      let current: boolean = true;
      const result: Result<boolean> = await guard.run<boolean>(new WeiboWriteOperation('A', 'like', 'post', 'false'),
        async (): Promise<Result<boolean>> => { current = false; return Result.ok<boolean>(true); },
        (): boolean => current);
      expect(result.success).assertFalse();
      expect(result.authRequired).assertTrue();
    });
    it('returning_to_the_original_account_reconciles_a_stale_success_without_resending', 0, async (): Promise<void> => {
      const guard: WriteOperationGuard = new WriteOperationGuard();
      const operation: WeiboWriteOperation = new WeiboWriteOperation('A', 'publish', '', 'same draft');
      let writes: number = 0;
      let current: boolean = true;
      const action = async (): Promise<Result<boolean>> => {
        writes++;
        current = false;
        return Result.ok<boolean>(true);
      };
      expect((await guard.run<boolean>(operation, action, (): boolean => current)).success).assertFalse();
      current = true;
      const reconciled: Result<boolean> = await guard.run<boolean>(operation, action, (): boolean => current);
      expect(reconciled.success).assertTrue();
      expect(writes).assertEqual(1);
      await guard.run<boolean>(operation, async (): Promise<Result<boolean>> => {
        writes++; return Result.ok<boolean>(true);
      });
      expect(writes).assertEqual(2);
    });
    it('repository_guards_publish_comment_message_and_repost_receipts', 0, async (): Promise<void> => {
      const client: SafetyWriteClient = new SafetyWriteClient();
      const repository: WeiboRepository = new WeiboRepository(client, new WriteOperationGuard());
      await repository.publish('p1-regression-publish');
      const publish = await repository.publish('p1-regression-publish');
      expect(publish.failureKind).assertEqual(ApiFailureKind.RESULT_UNKNOWN);
      await repository.createCommentDetail('p1-regression-comment', 'once');
      await repository.createCommentDetail('p1-regression-comment', 'once');
      await repository.sendDirectMessage('p1-regression-peer', 'A', 'once');
      await repository.sendDirectMessage('p1-regression-peer', 'A', 'once');
      await repository.repost('p1-regression-repost', '', 'once');
      await repository.repost('p1-regression-repost', '', 'once');
      expect(client.writes).assertEqual(4);
    });
    it('empty_and_unrecognized_receipts_never_allow_duplicate_side_effects', 0, async (): Promise<void> => {
      const client: SafetyWriteClient = new SafetyWriteClient();
      const repository: WeiboRepository = new WeiboRepository(client, new WriteOperationGuard());
      client.response = Result.ok<string>('');
      expect((await repository.publish('p1-empty-publish')).failureKind).assertEqual(ApiFailureKind.RESULT_UNKNOWN);
      await repository.publish('p1-empty-publish');
      expect((await repository.sendDirectMessage('p1-empty-peer', 'A', 'once')).failureKind).assertEqual(ApiFailureKind.RESULT_UNKNOWN);
      await repository.sendDirectMessage('p1-empty-peer', 'A', 'once');
      client.response = Result.ok<string>('{}');
      expect((await repository.repost('p1-malformed-repost', '', 'once')).failureKind).assertEqual(ApiFailureKind.RESULT_UNKNOWN);
      await repository.repost('p1-malformed-repost', '', 'edited');
      expect((await repository.like('p1-malformed-like', false)).failureKind).assertEqual(ApiFailureKind.RESULT_UNKNOWN);
      await repository.like('p1-malformed-like', false);
      expect((await repository.follow('p1-malformed-follow', false)).failureKind).assertEqual(ApiFailureKind.RESULT_UNKNOWN);
      await repository.follow('p1-malformed-follow', false);
      expect((await repository.favorite('p1-malformed-favorite', false)).failureKind).assertEqual(ApiFailureKind.RESULT_UNKNOWN);
      await repository.favorite('p1-malformed-favorite', false);
      expect((await repository.deletePost('p1-malformed-delete', '')).failureKind).assertEqual(ApiFailureKind.RESULT_UNKNOWN);
      await repository.deletePost('p1-malformed-delete', '');
      expect(client.writes).assertEqual(7);
    });
    it('a_malformed_success_receipt_is_uncertain_and_legacy_comment_entry_cannot_bypass_the_guard', 0, async (): Promise<void> => {
      const client: SafetyWriteClient = new SafetyWriteClient();
      client.response = Result.ok<string>('{}');
      const repository: WeiboRepository = new WeiboRepository(client, new WriteOperationGuard());
      const first = await repository.createCommentDetail('p1-malformed-comment', 'once');
      expect(first.failureKind).assertEqual(ApiFailureKind.RESULT_UNKNOWN);
      await repository.createComment('p1-malformed-comment', 'edited');
      expect(client.writes).assertEqual(1);
    });
  });
}
