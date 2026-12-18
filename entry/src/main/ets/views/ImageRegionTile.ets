import { AppIconName } from '../common/constants/AppIconName';
import { AppIconButton } from '../common/components/AppIconButton';
import { AppTextStyle, AppTextRole } from '../common/styles/AppVisualStyles';
import { image } from '@kit.ImageKit';
import { DecodedImageLease, decodeImage } from '../service/ImageResources';
import { MediaRequestCancellation } from '../service/MediaRequestCancellation';

/** 只解码可见区域，离屏释放；长图和缩放清晰区域共用。 */
@ComponentV2
export struct ImageRegionTile {
  @Param imageUrl: string = '';
  @Param regionX: number = 0;
  @Param regionY: number = 0;
  @Param regionWidth: number = 0;
  @Param regionHeight: number = 0;
  @Param sidePx: number = 720;
  @Param showStatus: boolean = false;
  @Local loading: boolean = false;
  @Local failed: boolean = false;
  @Local map: image.PixelMap | undefined = undefined;
  private token: MediaRequestCancellation = new MediaRequestCancellation();
  private lease: DecodedImageLease | undefined = undefined;
  private visible: boolean = false;

  aboutToDisappear(): void { this.stop(); }
  private stop(): void {
    this.token.cancel(); this.map = undefined;
    this.lease?.release(); this.lease = undefined;
  }
  @Monitor('regionX', 'regionY', 'regionWidth', 'regionHeight', 'imageUrl')
  private changed(): void { if (this.visible) { this.load(); } }
  private async load(force: boolean = false): Promise<void> {
    this.stop();
    if (this.regionWidth <= 0 || this.regionHeight <= 0) { return; }
    this.loading = true; this.failed = false;
    const token = new MediaRequestCancellation(); this.token = token;
    const region: image.Region = { x: Math.floor(this.regionX), y: Math.floor(this.regionY),
      size: { width: Math.max(1, Math.floor(this.regionWidth)), height: Math.max(1, Math.floor(this.regionHeight)) } };
    const lease: DecodedImageLease | undefined = await decodeImage(this.imageUrl, this.sidePx, token, force, region);
    if (token.cancelled || !this.visible) { await lease?.release(); return; }
    this.loading = false; this.failed = lease === undefined;
    this.lease = lease; this.map = lease?.pixelMap;
  }
  build() {
    Stack() {
      if (this.map !== undefined) { Image(this.map).width('100%').height('100%').objectFit(ImageFit.Fill) }
      if (this.showStatus && this.loading) {
        LoadingProgress().width($r('app.float.progress_size')).height($r('app.float.progress_size'))
      }
      if (this.showStatus && this.failed) {
        Column({ space: $r('app.float.space_8') }) {
          Text($r('app.string.media_load_failed')).attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
            .fontColor($r('sys.color.white'))
          AppIconButton({ icon: AppIconName.RETRY_IMAGE, label: $r('app.string.image_retry_accessibility'), tint: $r('sys.color.white'),
            onTap: (): void => { this.load(true); } })
        }
      }
    }.width('100%').height('100%')
    .onVisibleAreaChange([0, 0.01], (visible: boolean, ratio: number): void => {
      const active: boolean = visible && ratio > 0;
      if (active !== this.visible) { this.visible = active; if (active) { this.load(); } else { this.stop(); } }
    })
  }
}
