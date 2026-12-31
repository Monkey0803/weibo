import { AppIconName } from '../common/constants/AppIconName';
import { AppIconButton } from '../common/components/AppIconButton';
import { ImageDisplayViewModel } from '../viewmodel/ImageDisplayViewModel';
import { AppTextRole, AppTextStyle } from '../common/styles/AppVisualStyles';

/** 列表与预览共用的图片状态展示；不通过原生 URL 旁路缓存。 */
@ComponentV2
export struct CachedNetworkImage {
  @Param imageUrl: string = '';
  @Param previewUrl: string = '';
  // 小尺寸媒体槽位可提供文字后备，避免完整失败操作区溢出。
  @Param failureLabel: ResourceStr = '';
  @Param fitMode: ImageFit = ImageFit.Cover;
  @Param sidePx: number = 720;
  @Param small: boolean = false;
  @Param compactFailure: boolean = false;
  @Param active: boolean = true;
  @Param retryId: number = 0;
  @Event onImageInfo: (pixelWidth: number, pixelHeight: number, animated: boolean) => void =
    (_width: number, _height: number, _animated: boolean): void => {};
  @Local vm: ImageDisplayViewModel = new ImageDisplayViewModel();
  private disposed: boolean = false;

  aboutToAppear(): void { this.disposed = false; this.load(); }
  aboutToDisappear(): void { this.disposed = true; this.vm.stop(); }
  aboutToRecycle(): void { this.disposed = true; this.vm.stop(); }
  aboutToReuse(): void { this.disposed = false; this.load(this.retryId > 0); }
  @Monitor('imageUrl', 'active', 'retryId', 'sidePx')
  private sourceChanged(): void { if (!this.disposed) { this.load(this.retryId > 0); } }
  private async load(force: boolean = false): Promise<void> {
    if (!this.active) { this.vm.stop(); return; }
    await this.vm.load(this.imageUrl, this.sidePx, this.small, this.previewUrl, force);
    if (!this.disposed && this.active && this.vm.pixelMap !== undefined) {
      this.onImageInfo(this.vm.pixelWidth, this.vm.pixelHeight, this.vm.animated);
    }
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      // 占位小图垫底，直到主图完成渲染后才移除，避免切换瞬间露出空白或黑底。
      if (this.vm.previewMap !== undefined && this.vm.previewMap !== this.vm.pixelMap) {
        Image(this.vm.previewMap).width('100%').height('100%').objectFit(this.fitMode)
      }
      if (this.vm.pixelMap !== undefined) {
        Image(this.vm.pixelMap).width('100%').height('100%').objectFit(this.fitMode)
          .onComplete((): void => { this.vm.releasePlaceholder(); })
      } else if (this.vm.previewMap !== undefined) {
        Image(this.vm.previewMap).width('100%').height('100%').objectFit(this.fitMode)
      }
      if (this.vm.loading) {
        LoadingProgress().width($r('app.float.progress_size')).height($r('app.float.progress_size'))
          .accessibilityText($r('app.string.image_loading'))
          .align(this.vm.previewMap === undefined ? Alignment.Center : Alignment.TopEnd)
          .margin(this.vm.previewMap === undefined ? 0 : $r('app.float.space_12'))
      }
      if (this.vm.failed && this.failureLabel !== '') {
        Text(this.failureLabel).attributeModifier(new AppTextStyle(AppTextRole.COMPACT))
          .fontColor($r('app.color.hm_text_secondary')).width('100%')
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).textAlign(TextAlign.Center)
      } else if (this.vm.failed && this.compactFailure) {
        AppIconButton({ icon: AppIconName.RETRY_IMAGE, label: $r('app.string.image_retry_tile'),
          onTap: (): void => { this.load(true); } })
      } else if (this.vm.failed) {
        Column({ space: $r('app.float.space_8') }) {
          Text(this.vm.previewMap !== undefined ? $r('app.string.image_hd_failed') :
            this.vm.offline ? $r('app.string.image_offline') : $r('app.string.media_load_failed'))
            .attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
            .fontColor($r('app.color.hm_text_primary')).textAlign(TextAlign.Center)
          AppIconButton({ icon: AppIconName.RETRY_IMAGE, label: $r('app.string.image_retry_accessibility'),
            onTap: (): void => { this.load(true); } })
        }
        .padding($r('app.float.space_12')).backgroundColor($r('app.color.hm_card_background'))
        .borderRadius($r('app.float.radius_control'))
      }
    }.width('100%').height('100%')
  }
}
