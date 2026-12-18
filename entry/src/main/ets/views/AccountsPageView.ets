import { confirmRemoval } from '../common/components/ConfirmRemoval';
import { AppIconName } from '../common/constants/AppIconName';
import { AppActionLabel } from '../common/components/AppActionLabel';
import { AppCardStyle, AppCardRole } from '../common/styles/AppVisualStyles';
import { AppTextStyle, AppTextRole } from '../common/styles/AppVisualStyles';
import { AccountSummary } from '../model/AccountModels';
import { RouterConstants } from '../common/constants/RouterConstants';
import { authViewModel } from '../viewmodel/AuthViewModel';
import { profileTabViewModel } from '../viewmodel/ProfileViewModel';
import { postInteractionViewModel } from '../viewmodel/PostInteractionViewModel';
import { notificationService } from '../service/NotificationService';
import { ResponsiveContent } from './ResponsiveContent';
import { ThemeColorController } from '../service/ThemeColorController';
import { safeArea } from '../service/SafeAreaController';

@ComponentV2
export struct AccountsPageView {
  @Param navPathStack: NavPathStack = new NavPathStack();
  @Local switching: boolean = false;
  @Local busyUserId: string = '';

  private clearSessionContent(): void {
    profileTabViewModel.clear();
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
    this.switching = true;
    this.busyUserId = account.userId;
    const success: boolean = await authViewModel.switchAccount(account.userId);
    this.busyUserId = '';
    this.clearSessionContent();
    if (success) {
      notificationService.showSuccess(this.getUIContext(), $r('app.string.account_switch_success'));
      await profileTabViewModel.load(authViewModel.userId);
    } else {
      notificationService.showError(this.getUIContext(), $r('app.string.account_switch_failed'));
    }
  }

  private confirmAccountRemoval(account: AccountSummary): void {
    const accounts = authViewModel.accounts;
    confirmRemoval(this.getUIContext(), $r('app.string.account_remove_title', account.userId),
      account.active ? $r('app.string.account_remove_active') : $r('app.string.account_remove_saved'),
      $r('app.string.action_remove_account'), (): void => {
        if (accounts === authViewModel.accounts) { this.removeAccount(account); }
      });
  }

  private async removeAccount(account: AccountSummary): Promise<void> {
    if (this.busyUserId.length > 0) {
      return;
    }
    this.switching = false;
    this.busyUserId = account.userId;
    const removed: boolean = await authViewModel.removeAccount(account.userId);
    if (!removed) {
      this.busyUserId = '';
      notificationService.showError(this.getUIContext(), $r('app.string.logout_failed'));
      return;
    }
    this.busyUserId = '';
    if (account.active) {
      this.clearSessionContent();
    }
  }

  @Builder
  private accountRow(account: AccountSummary) {
    Column({ space: $r('app.float.space_12') }) {
      Column({ space: $r('app.float.space_4') }) {
        Text($r('app.string.account_user_id', account.userId))
          .attributeModifier(new AppTextStyle(AppTextRole.BODY))
          .fontColor($r('app.color.hm_text_primary'))
          .width('100%')
        Text(account.active ? $r('app.string.account_current') : $r('app.string.account_saved'))
          .attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
          .fontColor(account.active ? ThemeColorController.brand() : $r('app.color.hm_text_secondary'))
          .width('100%')
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.End, alignItems: ItemAlign.Center }) {
        if (!account.active) {
          Button() {
            AppActionLabel({ icon: AppIconName.ACCOUNT_SWITCH, label: this.switching && this.busyUserId === account.userId ?
              $r('app.string.action_processing') : $r('app.string.action_switch_account') })
          }
          .accessibilityText($r('app.string.action_switch_account'))
          .fontSize($r('app.float.type_body_size'))
          .labelStyle({ maxLines: 2 })
          .type(ButtonType.Normal)
          .borderRadius($r('app.float.radius_control'))
          .padding({ left: $r('app.float.space_16'), right: $r('app.float.space_16'),
            top: $r('app.float.space_8'), bottom: $r('app.float.space_8') })
          .buttonStyle(ButtonStyleMode.TEXTUAL)
          .enabled(this.busyUserId.length === 0)
          .onClick(() => this.switchAccount(account))
          .constraintSize({ minHeight: $r('app.float.control_min_height'), maxWidth: '100%' })
        }
        Button() {
          AppActionLabel({ icon: AppIconName.ACCOUNT_REMOVE, label: !this.switching && this.busyUserId === account.userId ?
              $r('app.string.action_processing') : $r('app.string.action_remove_account'),
            tint: $r('app.color.hm_error') })
        }
        .accessibilityText($r('app.string.account_remove_title', account.userId))
        .fontSize($r('app.float.type_body_size'))
        .labelStyle({ maxLines: 2 })
        .type(ButtonType.Normal)
        .borderRadius($r('app.float.radius_control'))
        .padding({ left: $r('app.float.space_16'), right: $r('app.float.space_16'),
          top: $r('app.float.space_8'), bottom: $r('app.float.space_8') })
        .buttonStyle(ButtonStyleMode.TEXTUAL)
        .fontColor($r('app.color.hm_error'))
        .enabled(this.busyUserId.length === 0)
        .onClick(() => this.confirmAccountRemoval(account))
        .constraintSize({ minHeight: $r('app.float.control_min_height'), maxWidth: '100%' })
      }.width('100%')
    }
    .width('100%')
    .attributeModifier(new AppCardStyle(AppCardRole.LIST))
    .borderRadius($r('app.float.radius_list_card'))
    .backgroundColor($r('app.color.hm_card_background'))
  }

  build() {
    ResponsiveContent() {
      Column() {
        Column({ space: $r('app.float.space_12') }) {
          List() {
            ListItem() {
              Text($r('app.string.accounts_security_notice'))
                .attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
                .fontColor($r('app.color.hm_text_secondary'))
                .width('100%')
            }
            .margin({ bottom: $r('app.float.space_12') })
            if (authViewModel.accounts.length === 0) {
              ListItem() {
                Text($r('app.string.accounts_empty')).attributeModifier(new AppTextStyle(AppTextRole.BODY))
                  .fontColor($r('app.color.hm_text_secondary'))
                  .width('100%').textAlign(TextAlign.Center)
                  .padding($r('app.float.space_20'))
              }
            } else {
              ForEach(authViewModel.accounts, (account: AccountSummary) => {
                ListItem() { this.accountRow(account) }
                  .margin({ bottom: $r('app.float.space_12') })
              }, (account: AccountSummary) => account.userId)
            }
          }
          .layoutWeight(1)
          .width('100%')
          Button() {
              AppActionLabel({ icon: AppIconName.ACCOUNT_ADD, label: $r('app.string.action_add_account'), tint: Color.White })
            }
            .accessibilityText($r('app.string.action_add_account')).fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
            .type(ButtonType.Normal).borderRadius($r('app.float.radius_control'))
            .padding({ left: $r('app.float.space_16'), right: $r('app.float.space_16'),
              top: $r('app.float.space_8'), bottom: $r('app.float.space_8') })
            .width('100%')
            .flexShrink(0)
            .enabled(this.busyUserId.length === 0)
            .onClick(() => this.addAccount())
          .constraintSize({ minHeight: $r('app.float.control_min_height') })
        }
        .width('100%').height('100%')
        .padding($r('app.float.space_16'))
      }
      .width('100%').height('100%')
      .padding({ top: safeArea.contentTopInsetVp, bottom: safeArea.bottomInsetVp })
    }
  }
}
