import {
  CapsuleSegmentButtonV2,
  ColorMetrics,
  LengthMetrics,
  SegmentButtonV2Items
} from '@kit.ArkUI';
import { MaterialController } from '../../service/MaterialController';

export interface AppSegmentButtonConfig {
  immersive?: boolean;
  inMaterialScope?: boolean;
  width?: Length;
  maxFontScale?: number;
}

@ComponentV2
export struct AppSegmentButton {
  @Param items: SegmentButtonV2Items = new SegmentButtonV2Items([]);
  @Param selectedIndex: number = 0;
  @Param config: AppSegmentButtonConfig = {};
  @Event onSelectedIndexChange: (index: number) => void = () => {};

  private materialMode(): boolean {
    return this.config.inMaterialScope === true && this.config.immersive === true &&
      MaterialController.materialUsable();
  }

  private itemFontColor(material: boolean): ColorMetrics {
    try {
      return ColorMetrics.resourceColor(material
        ? $r('sys.color.font_secondary') : $r('app.color.hm_text_secondary'));
    } catch (error) {
      console.warn('AppSegmentButton.itemFontColor failed');
      return ColorMetrics.rgba(128, 128, 128);
    }
  }

  private itemSelectedFontColor(material: boolean): ColorMetrics {
    try {
      return ColorMetrics.resourceColor(material
        ? $r('sys.color.font_primary') : $r('app.color.hm_text_primary'));
    } catch (error) {
      console.warn('AppSegmentButton.itemSelectedFontColor failed');
      return ColorMetrics.rgba(128, 128, 128);
    }
  }

  private itemSelectedBackgroundColor(material: boolean): ColorMetrics {
    try {
      return ColorMetrics.resourceColor(material
        ? $r('app.color.hm_action_glass_fill') : $r('app.color.hm_card_background'));
    } catch (error) {
      console.warn('AppSegmentButton.itemSelectedBackgroundColor failed');
      return ColorMetrics.rgba(0, 0, 0, 0);
    }
  }

  private buttonBackgroundColor(material: boolean): ColorMetrics | undefined {
    try {
      return material ? undefined : ColorMetrics.resourceColor($r('app.color.hm_card_glass'));
    } catch (error) {
      console.warn('AppSegmentButton.buttonBackgroundColor failed');
      return undefined;
    }
  }

  private buttonRadius(): LengthMetrics {
    return LengthMetrics.resource($r('app.float.radius_content_card'));
  }

  private buttonPadding(): LengthMetrics {
    return LengthMetrics.resource($r('app.float.segment_button_padding'));
  }

  private itemRadius(): LengthMetrics {
    return LengthMetrics.resource($r('app.float.segment_button_item_radius'));
  }

  build() {
    Column() {
      CapsuleSegmentButtonV2({
        items: this.items,
        selectedIndex: this.selectedIndex,
        $selectedIndex: (index: number): void => {
          this.onSelectedIndexChange(index);
        },
        itemFontColor: this.itemFontColor(this.materialMode()),
        itemMaxFontScale: this.config.maxFontScale,
        itemSelectedFontColor: this.itemSelectedFontColor(this.materialMode()),
        itemSelectedBackgroundColor: this.itemSelectedBackgroundColor(this.materialMode()),
        itemBorderRadius: this.itemRadius(),
        buttonBackgroundColor: this.buttonBackgroundColor(this.materialMode()),
        buttonBackgroundBlurStyle: this.materialMode() ? undefined : BlurStyle.COMPONENT_THICK,
        buttonBorderRadius: this.buttonRadius(),
        buttonPadding: this.buttonPadding(),
        backgroundSystemMaterial: MaterialController.segmentMaterial(this.materialMode())
      })
    }
    .width(this.config.width ?? '100%')
  }
}
