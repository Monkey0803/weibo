import { AppIconName } from '../common/constants/AppIconName';
import { AppIcon } from '../common/components/AppIcon';
import { AppTextStyle, AppTextRole } from '../common/styles/AppVisualStyles';
import { WeiboLiveState } from '../model/WeiboModels';

@ComponentV2
export struct WeiboLiveCard {
  @Param posterUrl: string = '';
  @Param title: string = '';
  @Param state: WeiboLiveState = WeiboLiveState.UNKNOWN;
  @Param cardHeight: Length = $r('app.float.media_single_height');
  @Event onOpen: () => void = (): void => {};
  @Local posterFailed: boolean = false;

  private stateLabel(): Resource {
    if (this.state === WeiboLiveState.ACTIVE) {
      return $r('app.string.live_state_active');
    }
    if (this.state === WeiboLiveState.ENDED) {
      return $r('app.string.live_state_ended');
    }
    return $r('app.string.live_state_unknown');
  }

  private stateColor(): ResourceColor {
    if (this.state === WeiboLiveState.ACTIVE) {
      return $r('app.color.hm_live_active');
    }
    if (this.state === WeiboLiveState.ENDED) {
      return $r('app.color.hm_live_ended');
    }
    return $r('app.color.hm_live_unknown');
  }

  private accessibilityLabel(): Resource {
    if (this.state === WeiboLiveState.ACTIVE) {
      return $r('app.string.live_accessibility_active');
    }
    if (this.state === WeiboLiveState.ENDED) {
      return $r('app.string.live_accessibility_ended');
    }
    return $r('app.string.live_accessibility_unknown');
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      if (this.posterUrl.length > 0 && !this.posterFailed) {
        Image(this.posterUrl)
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Cover)
          .onError((_error: ImageError) => this.posterFailed = true)
      } else {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor($r('app.color.hm_live_unknown'))
      }

      Column() {
        Blank()
        if (this.title.length > 0) {
          Text(this.title)
            .attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
            .fontWeight(FontWeight.Medium)
            .fontColor($r('sys.color.white'))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }
      }
      .width('100%')
      .height('100%')
      .padding($r('app.float.space_12'))
      .linearGradient({
        angle: 0,
        colors: [[$r('app.color.hm_preview_control'), 0.0], [Color.Transparent, 0.6]]
      })

      Row({ space: $r('app.float.space_4') }) {
        Text('●')
          .attributeModifier(new AppTextStyle(AppTextRole.METADATA))
          .fontColor($r('sys.color.white'))
        Text(this.stateLabel())
          .attributeModifier(new AppTextStyle(AppTextRole.METADATA))
          .fontWeight(FontWeight.Medium)
          .fontColor($r('sys.color.white'))
      }
      .padding({
        left: $r('app.float.space_8'),
        right: $r('app.float.space_8'),
        top: $r('app.float.space_4'),
        bottom: $r('app.float.space_4')
      })
      .position({ x: $r('app.float.space_12'), y: $r('app.float.space_12') })
      .backgroundColor(this.stateColor())
      .borderRadius($r('app.float.radius_media'))

      Row({ space: $r('app.float.space_8') }) {
        AppIcon({ icon: AppIconName.PLAY, iconSize: $r('app.float.icon_disclosure_size'), tint: $r('sys.color.white') })
        Text($r('app.string.action_watch_on_weibo'))
          .attributeModifier(new AppTextStyle(AppTextRole.SECONDARY))
          .fontWeight(FontWeight.Medium)
          .fontColor($r('sys.color.white'))
      }
      .padding({
        left: $r('app.float.space_12'),
        right: $r('app.float.space_12'),
        top: $r('app.float.space_8'),
        bottom: $r('app.float.space_8')
      })
      .backgroundColor($r('app.color.hm_preview_control'))
      .borderRadius($r('app.float.radius_media'))
    }
    .width('100%')
    .height(this.cardHeight)
    .clip(true)
    .borderRadius($r('app.float.radius_media'))
    .accessibilityText(this.accessibilityLabel())
    .onClick(() => this.onOpen())
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Up) {
        event.stopPropagation();
      }
    })
  }
}
