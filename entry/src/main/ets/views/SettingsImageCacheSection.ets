import { AppIconName } from '../common/constants/AppIconName';
import { promptAction } from '@kit.ArkUI';
import { appSettings } from '../model/AppSettings';
import { IMAGE_QUALITY_OPTIONS, IMAGE_CACHE_SIZE_OPTIONS } from '../model/SettingsOptions';
import { settingsViewModel } from '../viewmodel/SettingsViewModel';
import { ImageCacheSettingsViewModel, formatImageBytes } from '../viewmodel/ImageCacheSettingsViewModel';
import { imageCacheUsage } from '../service/ImageResources';
import { SettingsOptionRow } from './SettingsOptionRow';
import { AppTextStyle, AppTextRole } from '../common/styles/AppVisualStyles';
import { AppConfirmDialog } from '../common/components/AppConfirmDialog';
import { applyWeiboDialogSystemMaterial } from '../common/modifiers/SystemMaterialModifiers';

@ComponentV2
export struct SettingsImageCacheSection {
  @Local vm: ImageCacheSettingsViewModel = new ImageCacheSettingsViewModel();
  @Local dialogActive: boolean = false;
  private dialogId: number | undefined = undefined;
  private closeRequested: boolean = false;
  private disposed: boolean = false;

  aboutToAppear(): void { this.disposed = false; this.vm.refresh(); }
  aboutToDisappear(): void { this.disposed = true; this.closeDialog(); }

  private closeDialog(): void {
    if (!this.dialogActive) { return; }
    if (this.dialogId === undefined) { this.closeRequested = true; return; }
    this.getUIContext().getPromptAction().closeCustomDialog(this.dialogId);
    this.dialogId = undefined;
  }

  private async confirmClear(): Promise<void> {
    if (this.dialogActive || this.vm.clearing) { return; }
    this.dialogActive = true; this.closeRequested = false;
    const options: promptAction.CustomDialogOptions = {
      builder: (): void => { this.ConfirmContent(); }, autoCancel: true,
      onDidDisappear: (): void => { this.dialogActive = false; this.dialogId = undefined; }
    };
    applyWeiboDialogSystemMaterial(options, appSettings.immersiveOn);
    try {
      const id: number = await this.getUIContext().getPromptAction().openCustomDialog(options);
      if (!this.dialogActive) { return; }
      this.dialogId = id;
      if (this.disposed || this.closeRequested) { this.closeDialog(); }
    } catch (error) {
      this.dialogActive = false;
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.image_cache_open_failed') });
    }
  }

  @Builder
  ConfirmContent() {
    AppConfirmDialog({
      title: $r('app.string.image_cache_confirm_title'), message: $r('app.string.image_cache_confirm_message'),
      confirmLabel: $r('app.string.image_cache_confirm'),
      onCancel: (): void => this.closeDialog(),
      onConfirm: (): void => { this.closeDialog(); if (!this.disposed) { this.vm.clear(); } }
    })
  }

  @Builder
  Hint(text: ResourceStr) {
    Text(text).attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
      .fontColor($r('app.color.hm_text_secondary')).width('100%')
      .padding($r('app.float.list_card_padding'))
  }

  build() {
    Column() {
      SettingsOptionRow({ icon: AppIconName.IMAGE_QUALITY, title: $r('app.string.image_quality'),
        choice: IMAGE_QUALITY_OPTIONS, currentId: appSettings.imageQuality,
        onPick: (id: string): void => settingsViewModel.setImageQuality(id) })
      this.Hint($r('app.string.image_quality_hint'))
      Divider().color($r('app.color.hm_divider'))
      Row({ space: $r('app.float.icon_text_gap') }) {
        Text($r('app.string.image_cache_enabled')).attributeModifier(new AppTextStyle(AppTextRole.BODY))
          .fontColor($r('app.color.hm_text_primary')).layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: appSettings.imageCacheEnabled })
          .onChange((enabled: boolean): void => settingsViewModel.setImageCacheEnabled(enabled))
          .accessibilityText($r('app.string.image_cache_enabled'))
      }
      .width('100%').constraintSize({ minHeight: $r('app.float.row_single_min_height') })
      .padding($r('app.float.list_card_padding'))
      this.Hint($r('app.string.image_cache_hint'))
      Divider().color($r('app.color.hm_divider'))
      SettingsOptionRow({ icon: AppIconName.CACHE_CAPACITY, title: $r('app.string.image_cache_capacity'),
        choice: IMAGE_CACHE_SIZE_OPTIONS, currentId: appSettings.imageCacheSize,
        onPick: (id: string): void => settingsViewModel.setImageCacheSize(id) })
      this.Hint($r('app.string.image_cache_usage', formatImageBytes(imageCacheUsage.bytes), formatImageBytes(imageCacheUsage.pendingBytes)))
      Button(this.vm.clearing ? $r('app.string.image_cache_busy') : $r('app.string.image_cache_clear'))
        .fontSize($r('app.float.type_body_size')).labelStyle({ maxLines: 2 })
        .constraintSize({ minHeight: $r('app.float.control_min_height') })
        .margin($r('app.float.list_card_padding')).enabled(!this.vm.clearing && !this.dialogActive)
        .onClick((): void => { this.confirmClear(); }).id('image-cache-clear')
      if (this.vm.result !== '') { this.Hint(this.vm.result) }
    }
    .width('100%').backgroundColor($r('app.color.hm_card_background'))
    .borderRadius($r('app.float.radius_content_card'))
  }
}
