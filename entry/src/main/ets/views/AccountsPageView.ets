import { AccountSummary } from '../model/AccountModels';
import { RouterConstants } from '../common/constants/RouterConstants';
import { authViewModel } from '../viewmodel/AuthViewModel';
import { profileTabViewModel } from '../viewmodel/ProfileViewModel';
import { feedViewModel } from '../viewmodel/FeedViewModel';
import { postInteractionViewModel } from '../viewmodel/PostInteractionViewModel';
import { notificationService } from '../service/NotificationService';
import { ResponsiveContent } from './ResponsiveContent';
import { ThemeColorController } from '../service/ThemeColorController';
import { LoadState } from '../model/WeiboModels';

@ComponentV2
export struct AccountsPageView {
  @Param navPathStack: NavPathStack = new NavPathStack();
  @Local busyUserId: string = '';

  private clearSessionContent(): void {
    profileTabViewModel.clear();
    feedViewModel.clearProtected();
    postInteractionViewModel.clear();
  }

  private async addAccount(): Promise<void> {
    if (this.busyUserId.length > 0 || !await authViewModel.beginAddAccount()) {
      return;
    }
    this.clearSessionContent();
    this.navPathStack.pushPath(new NavPathInfo(RouterConstants.PAGE_LOGIN, ''));
  }

  private async switchAccount(account: AccountSummary): Promise<void> {
    if (account.active || this.busyUserId.length > 0) {
      return;
    }
    this.busyUserId = account.userId;
    const success: boolean = await authViewModel.switchAccount(account.userId);
    this.busyUserId = '';
    this.clearSessionContent();
    if (success) {
      await profileTabViewModel.load(authViewModel.userId);
      notificationService.showSuccess(this.getUIContext(), $r('app.string.account_switch_success'));
    } else if (authViewModel.state === LoadState.ERROR) {
      notificationService.showError(this.getUIContext(), authViewModel.errorMessage);
    } else {
      notificationService.showError(this.getUIContext(), $r('app.string.account_session_expired'));
      await this.addAccount();
    }
  }

  private async removeAccount(account: AccountSummary): Promise<void> {
    if (this.busyUserId.length > 0) {
      return;
    }
    this.busyUserId = account.userId;
    await authViewModel.removeAccount(account.userId);
    this.busyUserId = '';
    if (account.active) {
      this.clearSessionContent();
    }
  }

  @Builder
  private accountRow(account: AccountSummary) {
    Row({ space: $r('app.float.space_m') }) {
      Column({ space: $r('app.float.space_xs') }) {
        Text($r('app.string.account_user_id', account.userId))
          .fontSize($r('app.float.font_size_body'))
          .fontColor($r('app.color.hm_text_primary'))
        Text(account.active ? $r('app.string.account_current') : $r('app.string.account_saved'))
          .fontSize($r('app.float.font_size_caption'))
          .fontColor(account.active ? ThemeColorController.brand() : $r('app.color.hm_text_secondary'))
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      if (!account.active) {
        Button($r('app.string.action_switch_account')).buttonStyle(ButtonStyleMode.TEXTUAL)
          .enabled(this.busyUserId.length === 0)
          .onClick(() => this.switchAccount(account))
      }
      Button($r('app.string.action_remove_account')).buttonStyle(ButtonStyleMode.TEXTUAL)
        .fontColor($r('app.color.hm_error'))
        .enabled(this.busyUserId.length === 0)
        .onClick(() => this.removeAccount(account))
    }
    .width('100%')
    .padding($r('app.float.space_m'))
    .borderRadius($r('app.float.radius_card'))
    .backgroundColor($r('app.color.hm_card_background'))
  }

  build() {
    ResponsiveContent() {
      Column({ space: $r('app.float.space_m') }) {
        Text($r('app.string.accounts_security_notice'))
          .fontSize($r('app.float.font_size_caption'))
          .fontColor($r('app.color.hm_text_secondary'))
          .width('100%')
        if (authViewModel.accounts.length === 0) {
          Text($r('app.string.accounts_empty'))
            .fontColor($r('app.color.hm_text_secondary'))
            .width('100%').textAlign(TextAlign.Center)
            .padding($r('app.float.space_xl'))
        } else {
          List() {
            ForEach(authViewModel.accounts, (account: AccountSummary) => {
              ListItem() { this.accountRow(account) }
                .margin({ bottom: $r('app.float.space_m') })
            }, (account: AccountSummary) => account.userId)
          }
          .layoutWeight(1)
          .width('100%')
        }
        Button($r('app.string.action_add_account'))
          .width('100%')
          .enabled(this.busyUserId.length === 0)
          .onClick(() => this.addAccount())
      }
      .width('100%').height('100%')
      .padding($r('app.float.space_l'))
    }
  }
}
