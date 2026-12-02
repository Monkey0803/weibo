import { MaterialController } from '../../service/MaterialController';
import { deviceInfo } from '@kit.BasicServicesKit';
import { promptAction, uiMaterial } from '@kit.ArkUI';

interface WeiboSystemMaterialAttributeBridge {
  systemMaterial(material: uiMaterial.Material | undefined): void;
}

interface WeiboDialogMaterialOptionsBridge {
  systemMaterial?: uiMaterial.Material;
}

export function applyWeiboDialogSystemMaterial(options: promptAction.CustomDialogOptions,
  enabled: boolean): void {
  if (deviceInfo.apiAvailable('26.0.0')) {
    if (MaterialController.componentApiAvailable()) {
      const bridge: WeiboDialogMaterialOptionsBridge = options as WeiboDialogMaterialOptionsBridge;
      bridge.systemMaterial = MaterialController.dialogMaterial(enabled);
    }
  }
}

export class WeiboButtonSystemMaterialModifier implements AttributeModifier<ButtonAttribute> {
  private readonly enabled: boolean;
  private readonly lightEnabled: boolean;

  constructor(enabled: boolean, lightEnabled: boolean) {
    this.enabled = enabled;
    this.lightEnabled = lightEnabled;
  }

  applyNormalAttribute(instance: ButtonAttribute): void {
    if (deviceInfo.apiAvailable('26.0.0')) {
      if (MaterialController.componentApiAvailable()) {
        const bridge: WeiboSystemMaterialAttributeBridge = instance as WeiboSystemMaterialAttributeBridge;
        bridge.systemMaterial(MaterialController.glassInteractiveMaterial(this.enabled, this.lightEnabled));
      }
    }
  }
}

export class WeiboStackSystemMaterialModifier implements AttributeModifier<StackAttribute> {
  private readonly enabled: boolean;

  constructor(enabled: boolean) {
    this.enabled = enabled;
  }

  applyNormalAttribute(instance: StackAttribute): void {
    if (deviceInfo.apiAvailable('26.0.0')) {
      if (MaterialController.componentApiAvailable()) {
        const bridge: WeiboSystemMaterialAttributeBridge = instance as WeiboSystemMaterialAttributeBridge;
        bridge.systemMaterial(MaterialController.glassMaterial(this.enabled));
      }
    }
  }
}
