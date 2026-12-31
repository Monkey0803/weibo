import { WeiboMediaKind, WeiboPost } from '../model/WeiboModels';
import { WeiboMediaGrid } from './WeiboMediaGrid';
import { WeiboMediaTile } from './WeiboMediaTile';
import { WeiboLiveCard } from './WeiboLiveCard';
import { common } from '@kit.AbilityKit';
import { AppVideoPlayer } from '../common/components/AppVideoPlayer';
import { AdaptiveLayoutMetrics } from '../service/AdaptiveLayoutMetrics';
import { deviceService } from '../service/DeviceService';

@ComponentV2
export struct PostMediaContent {
  @Require @Param post: WeiboPost;
  @Param expanded: boolean = false;
  @Event onImage: (index: number) => void = (): void => {};
  @Event onLive: () => void = (): void => {};
  @Local mediaWidthVp: number = 0;
  private measuredMediaWidthVp: number = 0;

  aboutToReuse(): void {
    if (this.measuredMediaWidthVp > 0) {
      this.mediaWidthVp = this.measuredMediaWidthVp;
    }
  }

  private adaptiveSingleImageHeight(): Length {
    const resource: Resource = $r('app.float.media_single_height');
    try {
      const context: common.Context = this.getUIContext().getHostContext() as common.Context;
      const cap: number = AdaptiveLayoutMetrics.singleImageHeight(this.getUIContext().px2vp(context.resourceManager.getNumber(resource.id)),
        deviceService.windowHeightVp);
      const picture = this.post.media.pictures[0];
      if (picture !== undefined && picture.pixelWidth > 0 && picture.pixelHeight > 0 && this.mediaWidthVp > 0) {
        const minimum: number = this.getUIContext().px2vp(context.resourceManager.getNumber($r('app.float.media_grid_row_height').id));
        return Math.max(Math.min(minimum, cap), Math.min(cap, this.mediaWidthVp * picture.pixelHeight / picture.pixelWidth));
      }
      return cap;
    } catch (_err) {
      return resource;
    }
  }

  private adaptiveVideoHeight(): Length {
    const resource: Resource = $r('app.float.media_single_height');
    try {
      const context: common.Context = this.getUIContext().getHostContext() as common.Context;
      return AdaptiveLayoutMetrics.videoHeight(this.getUIContext().px2vp(context.resourceManager.getNumber(resource.id)),
        deviceService.windowHeightVp, this.expanded);
    } catch (_err) {
      return resource;
    }
  }

  private adaptiveGridHeight(resource: Resource, rowCount: number): Length {
    try {
      const context: common.Context = this.getUIContext().getHostContext() as common.Context;
      return AdaptiveLayoutMetrics.gridHeight(this.getUIContext().px2vp(context.resourceManager.getNumber(resource.id)),
        deviceService.windowHeightVp, rowCount);
    } catch (_err) {
      return resource;
    }
  }

  @Builder
  videoContent() {
    AppVideoPlayer({
      videoUrl: this.post.media.videoUrl,
      videoId: this.post.media.videoId,
      videoPostId: this.post.media.videoPostId || this.post.id,
      posterUrl: this.post.media.videoPosterUrl,
      initialDurationSeconds: this.post.media.videoDurationSeconds,
      playerHeight: this.adaptiveVideoHeight(),
      playerRadius: $r('app.float.radius_media'),
      coordinateInlinePlayback: true,
      pauseWhenHidden: true
    })
  }

  private imageGridHeight(): Length {
    const count: number = this.post.media.imageUrls.length;
    if (count <= 3) { return this.adaptiveGridHeight($r('app.float.media_grid_row_height'), 1); }
    if (count <= 6) { return this.adaptiveGridHeight($r('app.float.media_grid_two_rows_height'), 2); }
    return this.adaptiveGridHeight($r('app.float.media_grid_three_rows_height'), 3);
  }

  @Builder
  imageContent() {
    if (this.post.media.imageUrls.length === 1) {
      WeiboMediaTile({
        imageUrl: this.post.media.imageUrls[0],
        picture: this.post.media.pictures[0],
        imageIndex: 0, compactFailure: false,
        onOpen: (imageIndex: number) => this.onImage(imageIndex)
      })
        .height(this.adaptiveSingleImageHeight())
        .onAreaChange((_old: Area, area: Area): void => {
          this.measuredMediaWidthVp = Number(area.width);
          this.mediaWidthVp = this.measuredMediaWidthVp;
        })
    } else if (this.post.media.imageUrls.length === 2) {
      Row({ space: $r('app.float.media_grid_gap') }) {
        WeiboMediaTile({
          imageUrl: this.post.media.imageUrls[0],
          picture: this.post.media.pictures[0],
          imageIndex: 0,
          onOpen: (imageIndex: number) => this.onImage(imageIndex)
        }).layoutWeight(1)
        WeiboMediaTile({
          imageUrl: this.post.media.imageUrls[1],
          picture: this.post.media.pictures[1],
          imageIndex: 1,
          onOpen: (imageIndex: number) => this.onImage(imageIndex)
        }).layoutWeight(1)
      }
      .width('100%')
      .height(this.adaptiveGridHeight($r('app.float.media_double_height'), 1))
    } else {
      WeiboMediaGrid({
        imageUrls: this.post.media.imageUrls,
        pictures: this.post.media.pictures,
        gridHeight: this.imageGridHeight(),
        onOpen: (imageIndex: number) => this.onImage(imageIndex)
      })
    }
  }

  build() {
    if (this.post.media.kind === WeiboMediaKind.LIVE) {
      WeiboLiveCard({
        posterUrl: this.post.media.videoPosterUrl,
        title: this.post.media.pageTitle,
        state: this.post.media.liveState,
        cardHeight: this.adaptiveSingleImageHeight(),
        onOpen: () => this.onLive()
      })
    } else if (this.post.media.videoUrl.length > 0) {
      this.videoContent()
    } else if (this.post.media.imageUrls.length > 0) {
      this.imageContent()
    }
  }
}
