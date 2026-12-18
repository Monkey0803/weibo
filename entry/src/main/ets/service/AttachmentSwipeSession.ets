import { CommonConstants } from '../common/constants/CommonConstants';

/** 单指拖动的切图判定；不持有 UI、附件或文件，取消后须重新 begin。 */
export class AttachmentSwipeSession {
  private active: boolean = false;
  private viewportWidth: number = 0;
  private startX: number = 0;
  private horizontalLimit: number = 0;

  begin(viewportWidth: number, startX: number, horizontalLimit: number): void {
    this.active = Number.isFinite(viewportWidth) && viewportWidth > 0 &&
      Number.isFinite(startX) && Number.isFinite(horizontalLimit) && horizontalLimit >= 0;
    this.viewportWidth = viewportWidth;
    this.horizontalLimit = horizontalLimit;
    this.startX = Math.max(-horizontalLimit, Math.min(horizontalLimit, startX));
  }

  cancel(): void { this.active = false; }

  finish(offsetX: number, offsetY: number, imageIndex: number, imageCount: number): number {
    const wasActive: boolean = this.active;
    this.cancel();
    if (!wasActive || !Number.isFinite(offsetX) || !Number.isFinite(offsetY) ||
      imageCount <= 1 || imageIndex < 0 || imageIndex >= imageCount ||
      Math.abs(offsetX) <= Math.abs(offsetY) * CommonConstants.ATTACHMENT_SWIPE_AXIS_RATIO) { return 0; }
    const projectedX: number = this.startX + offsetX;
    const excess: number = projectedX - Math.max(-this.horizontalLimit, Math.min(this.horizontalLimit, projectedX));
    if (Math.abs(excess) < this.viewportWidth * CommonConstants.ATTACHMENT_SWIPE_WIDTH_RATIO) { return 0; }
    if (excess < 0 && imageIndex + 1 < imageCount) { return 1; }
    if (excess > 0 && imageIndex > 0) { return -1; }
    return 0;
  }
}
