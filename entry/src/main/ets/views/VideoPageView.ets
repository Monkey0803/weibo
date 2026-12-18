import { AppVideoPlayer } from '../common/components/AppVideoPlayer';
import { VideoRouteParam } from '../model/WeiboModels';
import { safeArea } from '../service/SafeAreaController';
import { ResponsiveContent } from './ResponsiveContent';
import { AdaptiveLayoutMetrics } from '../service/AdaptiveLayoutMetrics';
import { deviceService } from '../service/DeviceService';
import { common } from '@kit.AbilityKit';

@ComponentV2
export struct VideoPageView {
  @Param routeParam: VideoRouteParam = new VideoRouteParam('', '');

  private adaptiveVideoHeight(): Length {
    const resource: Resource = $r('app.float.video_height');
    try {
      const context: common.Context = this.getUIContext().getHostContext() as common.Context;
      return AdaptiveLayoutMetrics.videoHeight(this.getUIContext().px2vp(context.resourceManager.getNumber(resource.id)),
        deviceService.windowHeightVp, true);
    } catch (_err) {
      return resource;
    }
  }

  build() {
    ResponsiveContent() {
      Column({ space: $r('app.float.space_16') }) {
        Row().height(safeArea.contentTopInsetVp)
        AppVideoPlayer({
          videoUrl: this.routeParam.videoUrl,
      videoId: this.routeParam.videoId,
          videoPostId: this.routeParam.videoPostId,
          posterUrl: this.routeParam.posterUrl,
          playerHeight: this.adaptiveVideoHeight(),
          playerRadius: $r('app.float.radius_content_card'),
          coordinateInlinePlayback: true
        })
      }
      .width('100%')
      .height('100%')
      .padding({ left: $r('app.float.page_gutter'), right: $r('app.float.page_gutter') })
    }
  }
}
