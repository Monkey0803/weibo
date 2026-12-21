import { UIContext } from '@kit.ArkUI';
import { ApiFailureKind, Result } from '../model/WeiboModels';
import { notificationService } from './NotificationService';
import { weiboRepository } from './WeiboRepository';
import { WeiboSession } from './WeiboSession';
import { accountManager } from './AccountManager';
import { WriteVerificationSnapshot, WeiboWriteOperation, writeOperationGuard } from './WriteOperationGuard';

/** 复用提示和原生确认弹窗；读取成功也不自动认定失败或再次发送。 */
export function presentUnknownWrite<T>(uiContext: UIContext, result: Result<T>,
  current: () => boolean = (): boolean => true,
  handled: (operation: WeiboWriteOperation, snapshot: WriteVerificationSnapshot) => void = (_operation: WeiboWriteOperation, _snapshot: WriteVerificationSnapshot): void => {}): boolean {
  if (result.failureKind === ApiFailureKind.RATE_LIMITED) {
    notificationService.showError(uiContext, result.retryAfterMs > 0
      ? $r('app.string.error_rate_limited_wait', Math.ceil(result.retryAfterMs / 1000))
      : $r('app.string.error_rate_limited'));
    return true;
  }
  if (result.failureKind !== ApiFailureKind.RESULT_UNKNOWN || result.writeKey.length === 0) {
    return false;
  }
  const accountId: string = accountManager.activeUserId;
  const generation: number = WeiboSession.generation();
  notificationService.showWithAction(uiContext, $r('app.string.write_result_unknown'),
    $r('app.string.action_verify_write'), (): void => {
      if (current() && accountId === accountManager.activeUserId && generation === WeiboSession.generation()) {
        verifyUnknownWrite(uiContext, result.writeKey, accountId, current, handled);
      }
    });
  return true;
}

async function verifyUnknownWrite(uiContext: UIContext, key: string, accountId: string,
  current: () => boolean, handled: (operation: WeiboWriteOperation, snapshot: WriteVerificationSnapshot) => void): Promise<void> {
  const result: Result<WriteVerificationSnapshot> = await weiboRepository.verifyWrite(key);
  if (!current() || accountId !== accountManager.activeUserId) {
    return;
  }
  if (!result.success) {
    notificationService.showError(uiContext, $r('app.string.write_verify_failed'));
    return;
  }
  const snapshot: WriteVerificationSnapshot | undefined = result.data;
  if (snapshot === undefined) { return; }
  showWriteVerification(uiContext, key, snapshot, accountId, current, handled);
}

export function showWriteVerification(uiContext: UIContext, key: string, snapshot: WriteVerificationSnapshot,
  accountId: string, current: () => boolean,
  handled: (operation: WeiboWriteOperation, snapshot: WriteVerificationSnapshot) => void = (_operation: WeiboWriteOperation, _snapshot: WriteVerificationSnapshot): void => {}): void {
  const generation: number = WeiboSession.generation();
  let state: string = 'write_state_recent';
  if (snapshot.following !== undefined) {
    state = snapshot.following ? 'write_state_following' : 'write_state_not_following';
  } else if (snapshot.liked !== undefined) {
    state = snapshot.liked ? 'write_state_liked' : 'write_state_not_liked';
  } else if (snapshot.favorited !== undefined) {
    state = snapshot.favorited ? 'write_state_favorited' : 'write_state_not_favorited';
  }
  const context = uiContext.getHostContext();
  if (context === undefined) { return; }
  let stateLabel: string = '';
  try { stateLabel = context.resourceManager.getStringByNameSync(state); }
  catch (error) { console.warn('Verification state label unavailable'); }
  const summary: string = '\n\n' + stateLabel + '\n\n' +
    snapshot.summary.substring(0, 3000);
  const operation: WeiboWriteOperation | undefined = writeOperationGuard.operation(key);
  const params: AlertDialogParamWithOptions = {
    title: $r('app.string.action_verify_write'),
    message: $r('app.string.write_verify_message', summary),
    autoCancel: true,
    buttons: [
      { value: $r('app.string.action_cancel'), action: (): void => {} },
      {
        value: $r('app.string.action_confirm_handled'),
        action: (): void => {
          if (operation !== undefined && current() && accountId === accountManager.activeUserId &&
            generation === WeiboSession.generation() && writeOperationGuard.confirmHandled(key, snapshot.verification)) {
            handled(operation, snapshot);
            notificationService.showInfo(uiContext, $r('app.string.write_verification_closed'));
          }
        }
      },
      {
        value: $r('app.string.action_confirm_not_sent'),
        action: (): void => {
          if (current() && accountId === accountManager.activeUserId && generation === WeiboSession.generation() &&
            writeOperationGuard.confirmNotSent(key, snapshot.verification)) {
            notificationService.showInfo(uiContext, $r('app.string.write_retry_allowed'));
          }
        }
      }
    ]
  };
  uiContext.showAlertDialog(params);
}
