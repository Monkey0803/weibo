/**
 * 全局列表滚动活动状态。
 * 虚拟列表在滚动开始/结束时上报自身来源，列表项按需读取而不通过列表项参数透传，
 * 避免滚动状态变化触发整列表条目重新求值。
 */
@ObservedV2
export class ScrollActivityState {
  private activeSources: number[] = [];
  private nextSourceId: number = 0;
  @Trace active: boolean = false;

  createSource(): number {
    this.nextSourceId += 1;
    return this.nextSourceId;
  }

  setSourceActive(sourceId: number, active: boolean): void {
    const index: number = this.activeSources.indexOf(sourceId);
    if (active) {
      if (index < 0) { this.activeSources.push(sourceId); }
    } else if (index >= 0) {
      this.activeSources.splice(index, 1);
    } else {
      return;
    }
    const nextActive: boolean = this.activeSources.length > 0;
    if (this.active !== nextActive) { this.active = nextActive; }
  }
}

/** 全局唯一实例。 */
export const scrollActivity: ScrollActivityState = new ScrollActivityState();
