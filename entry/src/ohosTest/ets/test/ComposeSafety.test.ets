import { describe, expect, it } from '@ohos/hypium';
import { ComposePostRepository, ComposeViewModel } from '../../../main/ets/viewmodel/ComposeViewModel';
import { ComposeMediaAttachment } from '../../../main/ets/model/ComposeMediaModels';
import { ApiFailureKind, Result, WeiboPost } from '../../../main/ets/model/WeiboModels';
import { WeiboSession } from '../../../main/ets/service/WeiboSession';

class SafetyComposeRepository implements ComposePostRepository {
  invalidateDuringUpload: boolean = false;
  publishes: number = 0;
  interrupt: boolean = false;
  async uploadPicture(_path: string, _fileName: string, _contentType: string): Promise<Result<string>> {
    if (this.interrupt) { throw new Error('interrupted'); }
    if (this.invalidateDuringUpload) { WeiboSession.invalidateRequests(); }
    return Result.ok<string>('uploaded-in-old-session');
  }
  async publish(_text: string, _pictureIds: string[]): Promise<Result<WeiboPost>> {
    this.publishes++;
    return Result.fail<WeiboPost>('', false, ApiFailureKind.RESULT_UNKNOWN, 0, 'pending-receipt');
  }
}

export default function composeSafetyTest(): void {
  describe('ComposeSafety', (): void => {
    it('upload_rejection_retains_input_and_blocks_parallel_sends', 0, async (): Promise<void> => {
      const repo = new SafetyComposeRepository();
      repo.interrupt = true;
      const model = new ComposeViewModel(repo);
      model.text = 'draft';
      model.addAttachments([new ComposeMediaAttachment('id', '/invalid/test', '', 'test.png', 'image/png')]);
      const first = model.send();
      expect(model.uploadIndex).assertEqual(1);
      expect((await model.send()).success).assertFalse();
      expect((await first).failureKind).assertEqual(ApiFailureKind.NETWORK);
      expect(repo.publishes).assertEqual(0);
      expect(model.text).assertEqual('draft');
      expect(model.attachments.length).assertEqual(1);
      expect(model.uploadIndex).assertEqual(0);
      expect(model.sending).assertFalse();
    });
    it('account_change_during_upload_cannot_publish_the_draft_under_the_new_session', 0, async (): Promise<void> => {
      const repository: SafetyComposeRepository = new SafetyComposeRepository();
      repository.invalidateDuringUpload = true;
      const model: ComposeViewModel = new ComposeViewModel(repository);
      model.text = 'keep my draft';
      model.addAttachments([new ComposeMediaAttachment('p1-fixture', '/invalid/p1-fixture', '', 'fixture.png', 'image/png')]);
      const result: Result<WeiboPost> = await model.send();
      expect(result.authRequired).assertTrue();
      expect(repository.publishes).assertEqual(0);
      expect(model.text).assertEqual('keep my draft');
      expect(model.attachments.length).assertEqual(1);
      expect(model.attachments[0].pictureId).assertEqual('');
      expect(model.sending).assertFalse();
    });
    it('unknown_publish_keeps_the_draft_and_exposes_the_verification_key', 0, async (): Promise<void> => {
      const repository: SafetyComposeRepository = new SafetyComposeRepository();
      const model: ComposeViewModel = new ComposeViewModel(repository);
      model.text = 'keep until checked';
      const result: Result<WeiboPost> = await model.send();
      expect(result.writeKey).assertEqual('pending-receipt');
      expect(model.failureKind).assertEqual(ApiFailureKind.RESULT_UNKNOWN);
      expect(model.text).assertEqual('keep until checked');
      expect(model.sending).assertFalse();
    });
  });
}
