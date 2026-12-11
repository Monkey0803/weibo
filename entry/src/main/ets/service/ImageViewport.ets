/** 单图手势的纯几何模型；像素解码与 vp 布局分别由调用方负责。 */
@ObservedV2
export class ImageViewport {
  @Trace scale: number = 1;
  @Trace offsetX: number = 0;
  @Trace offsetY: number = 0;
  @Trace viewportWidth: number = 0;
  @Trace viewportHeight: number = 0;
  @Trace sourceWidth: number = 0;
  @Trace sourceHeight: number = 0;
  private startScale: number = 1;
  private startX: number = 0;
  private startY: number = 0;

  fittedWidth(): number {
    if (this.sourceWidth <= 0 || this.sourceHeight <= 0) { return this.viewportWidth; }
    return Math.min(this.viewportWidth, this.viewportHeight * this.sourceWidth / this.sourceHeight);
  }
  fittedHeight(): number {
    if (this.sourceWidth <= 0 || this.sourceHeight <= 0) { return this.viewportHeight; }
    return Math.min(this.viewportHeight, this.viewportWidth * this.sourceHeight / this.sourceWidth);
  }
  reset(): void { this.scale = 1; this.offsetX = 0; this.offsetY = 0; }
  begin(): void { this.startScale = this.scale; this.startX = this.offsetX; this.startY = this.offsetY; }
  zoom(ratio: number, centerX: number, centerY: number): void {
    const next: number = Math.max(1, Math.min(5, this.startScale * ratio));
    const x: number = centerX - this.viewportWidth / 2;
    const y: number = centerY - this.viewportHeight / 2;
    this.offsetX = x - (x - this.startX) * next / this.startScale;
    this.offsetY = y - (y - this.startY) * next / this.startScale;
    this.scale = next;
  }
  pan(x: number, y: number): void { this.offsetX = this.startX + x; this.offsetY = this.startY + y; }
  horizontalLimit(): number {
    return Math.max(0, (this.fittedWidth() * this.scale - this.viewportWidth) / 2);
  }
  clamp(): void {
    const x: number = this.horizontalLimit();
    const y: number = Math.max(0, (this.fittedHeight() * this.scale - this.viewportHeight) / 2);
    this.offsetX = Math.max(-x, Math.min(x, this.offsetX));
    this.offsetY = Math.max(-y, Math.min(y, this.offsetY));
    if (this.scale === 1) { this.offsetX = 0; this.offsetY = 0; }
  }
}
