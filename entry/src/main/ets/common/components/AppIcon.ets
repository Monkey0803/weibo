import { AppIconName } from '../constants/AppIconName';
import { HouseIcon } from '@yostar/keyline-icons/src/main/ets/icons/house';
import { SearchIcon } from '@yostar/keyline-icons/src/main/ets/icons/search';
import { UserIcon } from '@yostar/keyline-icons/src/main/ets/icons/user';
import { SlidersHorizontalIcon } from '@yostar/keyline-icons/src/main/ets/icons/sliders-horizontal';
import { HeartIcon } from '@yostar/keyline-icons/src/main/ets/icons/heart';
import { MessageIcon } from '@yostar/keyline-icons/src/main/ets/icons/message';
import { RefreshCwIcon } from '@yostar/keyline-icons/src/main/ets/icons/refresh-cw';
import { RepeatIcon } from '@yostar/keyline-icons/src/main/ets/icons/repeat';
import { SunIcon } from '@yostar/keyline-icons/src/main/ets/icons/sun';
import { MoonIcon } from '@yostar/keyline-icons/src/main/ets/icons/moon';
import { GlobeIcon } from '@yostar/keyline-icons/src/main/ets/icons/globe';
import { EyeOffIcon } from '@yostar/keyline-icons/src/main/ets/icons/eye-off';
import { HandOpenIcon } from '@yostar/keyline-icons/src/main/ets/icons/hand-open';
import { CirclesIcon } from '@yostar/keyline-icons/src/main/ets/icons/circles';
import { ImageIcon } from '@yostar/keyline-icons/src/main/ets/icons/image';
import { ZapIcon } from '@yostar/keyline-icons/src/main/ets/icons/zap';
import { PlayIcon } from '@yostar/keyline-icons/src/main/ets/icons/play';
import { PauseIcon } from '@yostar/keyline-icons/src/main/ets/icons/pause';
import { MoreHorizontalIcon } from '@yostar/keyline-icons/src/main/ets/icons/more-horizontal';
import { XIcon } from '@yostar/keyline-icons/src/main/ets/icons/x';
import { CircleXIcon } from '@yostar/keyline-icons/src/main/ets/icons/circle-x';
import { SendIcon } from '@yostar/keyline-icons/src/main/ets/icons/send';
import { ChevronUpIcon } from '@yostar/keyline-icons/src/main/ets/icons/chevron-up';
import { ChevronDownIcon } from '@yostar/keyline-icons/src/main/ets/icons/chevron-down';
import { ChevronRightIcon } from '@yostar/keyline-icons/src/main/ets/icons/chevron-right';
import { DownloadIcon } from '@yostar/keyline-icons/src/main/ets/icons/download';
import { MaximizeIcon } from '@yostar/keyline-icons/src/main/ets/icons/maximize';
import { MinimizeIcon } from '@yostar/keyline-icons/src/main/ets/icons/minimize';
import { TriangleAlertIcon } from '@yostar/keyline-icons/src/main/ets/icons/triangle-alert';
import { CircleStopIcon } from '@yostar/keyline-icons/src/main/ets/icons/circle-stop';
import { CircleCheckIcon } from '@yostar/keyline-icons/src/main/ets/icons/circle-check';
import { CircleAlertIcon } from '@yostar/keyline-icons/src/main/ets/icons/circle-alert';
import { InfoIcon } from '@yostar/keyline-icons/src/main/ets/icons/info';
import { FlameIcon } from '@yostar/keyline-icons/src/main/ets/icons/flame';
import { BellIcon } from '@yostar/keyline-icons/src/main/ets/icons/bell';
import { SquarePenIcon } from '@yostar/keyline-icons/src/main/ets/icons/square-pen';
import { CheckIcon } from '@yostar/keyline-icons/src/main/ets/icons/check';

/** 功能图标统一入口；尺寸由应用资源负责，第三方组件只接收 vp。 */
@ComponentV2
export struct AppIcon {
  @Param icon: AppIconName = AppIconName.BRAND;
  @Param iconSize: Resource = $r('app.float.icon_primary_size');
  @Param tint: ResourceColor = $r('app.color.hm_text_primary');
  private iconVp(): number {
    const uiContext = this.getUIContext();
    const context = uiContext.getHostContext();
    if (context === undefined) { return 0; }
    try {
      return uiContext.px2vp(context.resourceManager.getNumber(this.iconSize.id));
    } catch (error) {
      return 0;
    }
  }

  build() {
    Stack() {
      if (this.icon === AppIconName.BRAND) {
        Image($r('app.media.icon_ripple_chat'))
          .width(this.iconSize)
          .height(this.iconSize)
          .objectFit(ImageFit.Contain)
          .foregroundColor(this.tint)
          .fillColor(this.tint)
      } else if (this.icon === AppIconName.HOME) {
        HouseIcon({ iconSize: this.iconVp(), iconColor: this.tint })
      } else if (this.icon === AppIconName.SEARCH) {
        SearchIcon({ iconSize: this.iconVp(), iconColor: this.tint })
      } else if (this.icon === AppIconName.PERSON) {
        UserIcon({ iconSize: this.iconVp(), iconColor: this.tint })
      } else if (this.icon === AppIconName.SETTINGS) {
        SlidersHorizontalIcon({ iconSize: this.iconVp(), iconColor: this.tint })
      } else if (this.icon === AppIconName.HEART) {
        HeartIcon({ iconSize: this.iconVp(), iconColor: this.tint })
      } else if (this.icon === AppIconName.MESSAGE) {
        MessageIcon({ iconSize: this.iconVp(), iconColor: this.tint })
      } else if (this.icon === AppIconName.REFRESH) {
        RefreshCwIcon({ iconSize: this.iconVp(), iconColor: this.tint })
      } else if (this.icon === AppIconName.REPOST) {
        RepeatIcon({ iconSize: this.iconVp(), iconColor: this.tint })
      } else if (this.icon === AppIconName.SUN) {
        SunIcon({ iconSize: this.iconVp(), iconColor: this.tint })
      } else if (this.icon === AppIconName.MOON) {
        MoonIcon({ iconSize: this.iconVp(), iconColor: this.tint })
      } else if (this.icon === AppIconName.GLOBE) {
        GlobeIcon({ iconSize: this.iconVp(), iconColor: this.tint })
      } else if (this.icon === AppIconName.EYE_OFF) {
        EyeOffIcon({ iconSize: this.iconVp(), iconColor: this.tint })
      } else if (this.icon === AppIconName.GRIP) {
        HandOpenIcon({ iconSize: this.iconVp(), iconColor: this.tint })
      } else if (this.icon === AppIconName.RINGS) {
        CirclesIcon({ iconSize: this.iconVp(), iconColor: this.tint })
      } else if (this.icon === AppIconName.IMAGE) {
        ImageIcon({ iconSize: this.iconVp(), iconColor: this.tint })
      } else if (this.icon === AppIconName.BOLT) {
        ZapIcon({ iconSize: this.iconVp(), iconColor: this.tint })
      } else if (this.icon === AppIconName.PLAY) {
        PlayIcon({ iconSize: this.iconVp(), iconColor: this.tint })
      } else if (this.icon === AppIconName.PAUSE) {
        PauseIcon({ iconSize: this.iconVp(), iconColor: this.tint })
      } else if (this.icon === AppIconName.MORE) {
        MoreHorizontalIcon({ iconSize: this.iconVp(), iconColor: this.tint })
      } else if (this.icon === AppIconName.CLOSE) {
        XIcon({ iconSize: this.iconVp(), iconColor: this.tint })
      } else if (this.icon === AppIconName.CLOSE_CIRCLE) {
        CircleXIcon({ iconSize: this.iconVp(), iconColor: this.tint })
      } else if (this.icon === AppIconName.SEND) {
        SendIcon({ iconSize: this.iconVp(), iconColor: this.tint })
      } else if (this.icon === AppIconName.UP) {
        ChevronUpIcon({ iconSize: this.iconVp(), iconColor: this.tint })
      } else if (this.icon === AppIconName.DOWN) {
        ChevronDownIcon({ iconSize: this.iconVp(), iconColor: this.tint })
      } else if (this.icon === AppIconName.RIGHT) {
        ChevronRightIcon({ iconSize: this.iconVp(), iconColor: this.tint })
      } else if (this.icon === AppIconName.DOWNLOAD) {
        DownloadIcon({ iconSize: this.iconVp(), iconColor: this.tint })
      } else if (this.icon === AppIconName.MAXIMIZE) {
        MaximizeIcon({ iconSize: this.iconVp(), iconColor: this.tint })
      } else if (this.icon === AppIconName.MINIMIZE) {
        MinimizeIcon({ iconSize: this.iconVp(), iconColor: this.tint })
      } else if (this.icon === AppIconName.WARNING) {
        TriangleAlertIcon({ iconSize: this.iconVp(), iconColor: this.tint })
      } else if (this.icon === AppIconName.STOP) {
        CircleStopIcon({ iconSize: this.iconVp(), iconColor: this.tint })
      } else if (this.icon === AppIconName.SUCCESS) {
        CircleCheckIcon({ iconSize: this.iconVp(), iconColor: this.tint })
      } else if (this.icon === AppIconName.ERROR) {
        CircleAlertIcon({ iconSize: this.iconVp(), iconColor: this.tint })
      } else if (this.icon === AppIconName.INFO) {
        InfoIcon({ iconSize: this.iconVp(), iconColor: this.tint })
      } else if (this.icon === AppIconName.HOT) {
        FlameIcon({ iconSize: this.iconVp(), iconColor: this.tint })
      } else if (this.icon === AppIconName.BELL) {
        BellIcon({ iconSize: this.iconVp(), iconColor: this.tint })
      } else if (this.icon === AppIconName.COMPOSE) {
        SquarePenIcon({ iconSize: this.iconVp(), iconColor: this.tint })
      } else if (this.icon === AppIconName.CHECK) {
        CheckIcon({ iconSize: this.iconVp(), iconColor: this.tint })
      }
    }
    .width(this.iconSize)
    .height(this.iconSize)
    .accessibilityLevel('no-hide-descendants')
  }
}
