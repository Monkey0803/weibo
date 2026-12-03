import { AppTextStyle, AppTextRole } from '../common/styles/AppVisualStyles';
import { webview } from '@kit.ArkWeb';
import { WeiboSession } from '../service/WeiboSession';
import { authViewModel } from '../viewmodel/AuthViewModel';
import { notificationService } from '../service/NotificationService';
import { safeArea } from '../service/SafeAreaController';
import { ResponsiveContent } from './ResponsiveContent';
import { LoadState } from '../model/WeiboModels';
import { ThemeColorController } from '../service/ThemeColorController';

@ComponentV2
export struct LoginPageView {
  @Param navPathStack: NavPathStack = new NavPathStack();
  @Local checking: boolean = false;
  @Local currentUrl: string = '';
  private completed: boolean = false;
  private controller: webview.WebviewController = new webview.WebviewController();

  private async finish(): Promise<void> {
    this.checking = true;
    await authViewModel.refresh();
    if (authViewModel.state === LoadState.ERROR) {
      notificationService.showError(this.getUIContext(), $r('app.string.login_check_failed'));
    } else if (authViewModel.loggedIn) {
      this.completed = true;
      authViewModel.completeAddAccount();
      notificationService.showSuccess(this.getUIContext(), $r('app.string.login_success_continue'));
      // An explicit result notifies the originating page's onPop callback after sign-in succeeds.
      this.navPathStack.pop(new Object());
    } else {
      notificationService.showInfo(this.getUIContext(), $r('app.string.login_not_detected'));
    }
    this.checking = false;
  }

  aboutToDisappear(): void {
    if (!this.completed && authViewModel.addingAccount) {
      authViewModel.cancelAddAccount();
    }
  }

  build() {
    ResponsiveContent() {
      Column({ space: $r('app.float.space_12') }) {
        Row().height(safeArea.contentTopInsetVp)
        Text($r('app.string.login_intro'))
          .attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
          .fontColor($r('app.color.hm_text_secondary'))
          .width('100%')
        Text($r('app.string.web_login_notice'))
          .attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
          .fontColor(ThemeColorController.brand())
        Web({ src: WeiboSession.LOGIN_URL, controller: this.controller })
          .javaScriptAccess(true)
          .domStorageAccess(true)
          .layoutWeight(1)
          .width('100%')
          .borderRadius($r('app.float.radius_content_card'))
          .onPageEnd((event: OnPageEndEvent) => {
            this.currentUrl = event.url;
          })
        Button(this.checking ? $r('app.string.loading') : $r('app.string.login_finished')).fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
          .type(ButtonType.Normal).borderRadius($r('app.float.radius_control'))
          .padding({ left: $r('app.float.space_16'), right: $r('app.float.space_16'),
            top: $r('app.float.space_8'), bottom: $r('app.float.space_8') })
          .width('100%')
          .constraintSize({ minHeight: $r('app.float.control_min_height') })
          .enabled(!this.checking)
          .onClick(() => this.finish())
      }
      .width('100%').height('100%')
      .padding({ left: $r('app.float.page_gutter'), right: $r('app.float.page_gutter'), bottom: $r('app.float.space_16') })
    }
  }
}
