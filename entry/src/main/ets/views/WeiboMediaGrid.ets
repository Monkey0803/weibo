import { WeiboPicture } from '../model/WeiboModels';
import { WeiboMediaTile } from './WeiboMediaTile';

@ComponentV2
export struct WeiboMediaGrid {
  @Param imageUrls: string[] = [];
  @Param pictures: WeiboPicture[] = [];
  @Param gridHeight: Length = $r('app.float.media_grid_row_height');
  @Event onOpen: (imageIndex: number) => void = (imageIndex: number): void => {};

  private rowTemplate(): string {
    if (this.imageUrls.length <= 3) { return '1fr'; }
    return this.imageUrls.length <= 6 ? '1fr 1fr' : '1fr 1fr 1fr';
  }

  build() {
    Grid() {
      ForEach(this.imageUrls, (imageUrl: string, imageIndex: number) => {
        if (imageIndex < 9) {
          GridItem() {
            if (imageIndex === 8 && this.imageUrls.length > 9) {
              WeiboMediaTile({
                imageUrl: imageUrl,
                picture: this.pictures[imageIndex],
                imageIndex: imageIndex,
                remainingCount: this.imageUrls.length - 9,
                onOpen: (selectedIndex: number) => this.onOpen(selectedIndex)
              })
            } else {
              WeiboMediaTile({
                imageUrl: imageUrl,
                picture: this.pictures[imageIndex],
                imageIndex: imageIndex,
                onOpen: (selectedIndex: number) => this.onOpen(selectedIndex)
              })
            }
          }
        }
      }, (imageUrl: string, imageIndex: number) => imageUrl + imageIndex.toString())
    }
    .width('100%')
    .height(this.gridHeight)
    .columnsTemplate('1fr 1fr 1fr')
    .rowsTemplate(this.rowTemplate())
    .columnsGap($r('app.float.media_grid_gap'))
    .rowsGap($r('app.float.media_grid_gap'))
    .scrollBar(BarState.Off)
    .enableScrollInteraction(false)

  }
}
