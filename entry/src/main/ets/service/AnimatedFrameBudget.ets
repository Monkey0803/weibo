/** RGBA animation sizes are physical pixels, independent of UI dimensions. */
export class AnimatedFramePlan {
  readonly pixelWidth: number;
  readonly pixelHeight: number;
  readonly bytes: number;
  constructor(pixelWidth: number, pixelHeight: number, bytes: number) {
    this.pixelWidth = pixelWidth; this.pixelHeight = pixelHeight; this.bytes = bytes;
  }
}

export class AnimatedFrameReservation {
  readonly plan: AnimatedFramePlan;
  private readonly owner: AnimatedFrameBudget;
  private readonly maximum: number;
  private committed: boolean = false;
  private released: boolean = false;
  private actualBytes: number = 0;
  constructor(owner: AnimatedFrameBudget, plan: AnimatedFramePlan, maximum: number) {
    this.owner = owner; this.plan = plan; this.maximum = maximum;
  }
  commit(actualBytes: number): boolean {
    if (this.released || this.committed || !this.owner.commitReserved(this.plan.bytes, actualBytes, this.maximum)) { return false; }
    this.committed = true; this.actualBytes = actualBytes; return true;
  }
  release(): void {
    if (this.released) { return; } this.released = true;
    if (this.committed) { this.owner.releaseHeld(this.actualBytes); }
    else { this.owner.releaseReserved(this.plan.bytes); }
  }
}

/** Reserve before native decoding, so concurrent decodes cannot spend the same remaining bytes. */
export class AnimatedFrameBudget {
  private readonly limit: number;
  private held: number = 0;
  private reserved: number = 0;
  constructor(limit: number) { this.limit = Math.max(0, limit); }
  available(): number { return Math.max(0, this.limit - this.held - this.reserved); }
  heldBytes(): number { return this.held; }
  reserve(sourceWidth: number, sourceHeight: number, frameCount: number, maxSide: number,
    requestLimit: number): AnimatedFrameReservation | undefined {
    if (!Number.isFinite(sourceWidth) || !Number.isFinite(sourceHeight) || !Number.isFinite(frameCount) ||
      sourceWidth <= 0 || sourceHeight <= 0 || frameCount < 2 || maxSide <= 0) { return undefined; }
    const maximum: number = Math.min(Math.max(0, requestLimit), this.available());
    const pixels: number = Math.floor(maximum / (frameCount * 4));
    if (pixels < 1) { return undefined; }
    const scale: number = Math.min(1, maxSide / Math.max(sourceWidth, sourceHeight),
      Math.sqrt(pixels / (sourceWidth * sourceHeight)));
    let pixelWidth: number = Math.max(1, Math.floor(sourceWidth * scale));
    let pixelHeight: number = Math.max(1, Math.floor(sourceHeight * scale));
    if (pixelWidth * pixelHeight > pixels) {
      if (pixelWidth >= pixelHeight) { pixelWidth = Math.max(1, Math.floor(pixels / pixelHeight)); }
      else { pixelHeight = Math.max(1, Math.floor(pixels / pixelWidth)); }
    }
    const bytes: number = pixelWidth * pixelHeight * 4 * frameCount;
    if (bytes > maximum) { return undefined; }
    this.reserved += bytes;
    return new AnimatedFrameReservation(this, new AnimatedFramePlan(pixelWidth, pixelHeight, bytes), maximum);
  }
  commitReserved(estimate: number, actual: number, maximum: number): boolean {
    if (!Number.isFinite(actual) || actual <= 0 || actual > maximum ||
      this.held + this.reserved - estimate + actual > this.limit) { return false; }
    this.reserved -= estimate; this.held += actual; return true;
  }
  releaseReserved(bytes: number): void { this.reserved = Math.max(0, this.reserved - bytes); }
  releaseHeld(bytes: number): void { this.held = Math.max(0, this.held - bytes); }
}
