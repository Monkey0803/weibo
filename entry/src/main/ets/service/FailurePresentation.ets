import { UIContext } from '@kit.ArkUI';
import { ApiFailureKind, Result } from '../model/WeiboModels';
import { notificationService } from './NotificationService';

export class FailurePresentation {
  static requiresLogin<T>(result: Result<T>): boolean {
    return result.authRequired || result.failureKind === ApiFailureKind.NO_COOKIE ||
      result.failureKind === ApiFailureKind.AUTH_EXPIRED;
  }

  private static fallback(kind: ApiFailureKind): Resource {
    switch (kind) {
      case ApiFailureKind.NETWORK: return $r('app.string.failure_network');
      case ApiFailureKind.PARSE: return $r('app.string.failure_parse');
      case ApiFailureKind.API_REJECTED: return $r('app.string.failure_rejected');
      case ApiFailureKind.RESULT_UNKNOWN: return $r('app.string.mutation_result_unknown');
      default: return $r('app.string.mutation_failed');
    }
  }
  static message<T>(result: Result<T>): ResourceStr {
    // Never let a server message hide session expiry or cooldown instructions.
    if (FailurePresentation.requiresLogin(result)) {
      return $r('app.string.error_login_expired');
    }
    if (result.failureKind === ApiFailureKind.RATE_LIMITED) {
      return result.retryAfterMs > 0 ? $r('app.string.error_rate_limited_wait', Math.ceil(result.retryAfterMs / 1000)) :
        $r('app.string.error_rate_limited');
    }
    if (result.message.trim().length > 0) { return result.message; }
    if (result.failureKind === ApiFailureKind.HTTP_STATUS && result.statusCode > 0) {
      return $r('app.string.failure_http', result.statusCode);
    }
    return FailurePresentation.fallback(result.failureKind);
  }

  static show<T>(ui: UIContext, result: Result<T>, onLogin?: () => void): void {
    if (FailurePresentation.requiresLogin(result)) {
      if (onLogin !== undefined) {
        notificationService.showWithAction(ui, FailurePresentation.message<T>(result), $r('app.string.action_login'), onLogin);
        return;
      }
    }
    notificationService.showError(ui, FailurePresentation.message<T>(result));
  }
}
