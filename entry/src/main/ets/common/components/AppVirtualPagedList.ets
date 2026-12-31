import { scrollActivity } from '../../service/ScrollActivityState';

@Builder
function emptyVirtualListContent() {
}

@Builder
function emptyVirtualListItem(_item: RepeatItem<string>) {
}

/**
 * 长列表的统一容器：只负责虚拟化、预加载、滚动态和分页预取。
 * 业务状态、文案及具体列表项由页面通过 Builder 注入。
 */
@ComponentV2
export struct AppVirtualPagedList {
  @Param itemKeys: string[] = [];
  @Param scroller: Scroller = new Scroller();
  @Param cachedCount: number = 4;
  @Param reuseItems: boolean = true;
  @Param prefetchDistance: number = 3;
  @Param hasMore: boolean = false;
  @Param loadingMore: boolean = false;
  @Param loadMoreBlocked: boolean = false;
  @Param contentEndOffset: number = 0;
  @Param horizontalGutter: Length = $r('app.float.page_gutter');
  @Param springEdgeEffect: boolean = false;
  @BuilderParam leadingContent: () => void = emptyVirtualListContent;
  @BuilderParam itemContent: (item: RepeatItem<string>) => void = emptyVirtualListItem;
  @BuilderParam trailingContent: () => void = emptyVirtualListContent;
  @Event onFirstVisible: (index: number) => void = (_index: number): void => {};
  @Event onLoadMore: () => void = (): void => {};
  @Event onScrollingChanged: (scrolling: boolean) => void = (_scrolling: boolean): void => {};
  @Event onScrollOffsetChanged: (offsetVp: number) => void = (_offsetVp: number): void => {};
  @Event onViewportHeightChanged: (heightVp: number) => void = (_heightVp: number): void => {};
  @Event onViewportChanged: (widthVp: number, heightVp: number) => void =
    (_widthVp: number, _heightVp: number): void => {};
  private readonly scrollSourceId: number = scrollActivity.createSource();
  private scrolling: boolean = false;

  aboutToDisappear(): void {
    this.scrolling = false;
    scrollActivity.setSourceActive(this.scrollSourceId, false);
  }

  private maybeLoadMore(index: number): void {
    if (!this.hasMore || this.loadingMore || this.loadMoreBlocked || this.itemKeys.length === 0) {
      return;
    }
    const triggerIndex: number = Math.max(0, this.itemKeys.length - this.prefetchDistance);
    if (index >= triggerIndex) {
      this.onLoadMore();
    }
  }

  private updateScrollState(state: ScrollState): void {
    const scrolling: boolean = state !== ScrollState.Idle;
    if (this.scrolling === scrolling) {
      return;
    }
    this.scrolling = scrolling;
    scrollActivity.setSourceActive(this.scrollSourceId, scrolling);
    this.onScrollingChanged(scrolling);
  }

  @Builder
  private listContent() {
    List({ scroller: this.scroller }) {
      this.leadingContent()
      Repeat<string>(this.itemKeys)
        .each((repeatItem: RepeatItem<string>) => {
          if (repeatItem.index >= 0 && repeatItem.index < this.itemKeys.length) {
            ListItem() {
              this.itemContent(repeatItem)
            }
            .onAppear(() => this.maybeLoadMore(repeatItem.index))
          }
        })
        .key((key: string, _index: number): string => key)
        .virtualScroll({ reusable: this.reuseItems })
      this.trailingContent()
    }
    .width('100%')
    .height('100%')
    .padding({ left: this.horizontalGutter, right: this.horizontalGutter })
    .contentEndOffset(this.contentEndOffset)
    .cachedCount(this.cachedCount)
    .scrollBar(BarState.Off)
    .edgeEffect(this.springEdgeEffect ? EdgeEffect.Spring : EdgeEffect.None,
      { alwaysEnabled: this.springEdgeEffect })
    .onScrollIndex((start: number): void => this.onFirstVisible(start))
    .onReachEnd(() => {
      if (this.itemKeys.length === 0 && this.hasMore && !this.loadingMore && !this.loadMoreBlocked) {
        this.onLoadMore();
      }
    })
    .onDidScroll((_scrollOffset: number, state: ScrollState) => {
      this.updateScrollState(state);
      this.onScrollOffsetChanged(this.scroller.currentOffset().yOffset);
    })
    .onAreaChange((_oldArea: Area, newArea: Area) => {
      this.onViewportHeightChanged(Number(newArea.height));
      this.onViewportChanged(Number(newArea.width), Number(newArea.height));
    })
  }

  build() {
    this.listContent()
  }
}
