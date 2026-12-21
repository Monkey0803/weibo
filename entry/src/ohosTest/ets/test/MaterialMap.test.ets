import { describe, it, expect } from '@ohos/hypium';
import { hdsMaterial } from '@kit.UIDesignKit';
import { promptAction, uiMaterial } from '@kit.ArkUI';
import { deviceInfo } from '@kit.BasicServicesKit';
import { applyWeiboDialogSystemMaterial } from '../../../main/ets/common/modifiers/SystemMaterialModifiers';
import { MaterialController, WeiboMaterialComputeLevel,
  WeiboMaterialRuntimeState } from '../../../main/ets/service/MaterialController';

// 语义 id -> hdsMaterial 枚举 的纯映射单测（不触发设备能力探测）+ 玻璃开关语义。

export default function materialMapTest() {
  describe('MaterialController', () => {
    it('sheet_glass_is_opt_in_and_preserves_native_sheet_options', 0, () => {
      const legacy: SheetOptions = { height: SheetSize.MEDIUM, showClose: false };
      const glass: SheetOptions = { height: SheetSize.LARGE, showClose: true };
      MaterialController.sheetOptions(legacy, true);
      MaterialController.sheetOptions(glass, true, true);
      expect(legacy.height).assertEqual(SheetSize.MEDIUM);
      expect(legacy.showClose).assertFalse();
      expect(glass.height).assertEqual(SheetSize.LARGE);
      expect(glass.showClose).assertTrue();
      if (deviceInfo.apiAvailable('26.0.0')) { expect(legacy.systemMaterial === MaterialController.dialogMaterial(true)).assertTrue(); }
      if (deviceInfo.apiAvailable('26.0.0')) { expect(glass.systemMaterial === MaterialController.glassMaterial(true)).assertTrue(); }
    });
    it('sheet_content_transparency_requires_an_enabled_constructed_glass_material', 0, () => {
      expect(MaterialController.sheetGlassActive(false)).assertFalse();
      const available: boolean = MaterialController.materialUsable() && MaterialController.glassMaterial(true) !== undefined;
      expect(MaterialController.sheetGlassActive(true)).assertEqual(available);
      const disabled: SheetOptions = { height: SheetSize.MEDIUM };
      MaterialController.sheetOptions(disabled, false, true);
      // Native Material.empty 的 JS 包装对象不保证引用恒等，按能力检查显式关闭分支。
      if (deviceInfo.apiAvailable('26.0.0')) { expect(disabled.systemMaterial !== undefined).assertEqual(MaterialController.materialUsable()); }
    });
    it('component_api_probe_matches_runtime_version_guard', 0, () => {
      expect(MaterialController.componentApiAvailable()).assertEqual(deviceInfo.apiAvailable('26.0.0'));
    });

    it('dialog_bridge_preserves_options_and_forwards_both_switch_states', 0, () => {
      const on: promptAction.CustomDialogOptions = { builder: (): void => {}, autoCancel: false };
      const off: promptAction.CustomDialogOptions = { builder: (): void => {}, autoCancel: true };
      applyWeiboDialogSystemMaterial(on, true);
      applyWeiboDialogSystemMaterial(off, false);
      expect(on.autoCancel).assertFalse();
      expect(off.autoCancel).assertTrue();
      const usable: boolean = MaterialController.materialUsable();
      if (deviceInfo.apiAvailable('26.0.0')) { expect(on.systemMaterial !== undefined).assertEqual(usable); }
      if (deviceInfo.apiAvailable('26.0.0')) { expect(off.systemMaterial !== undefined).assertEqual(usable); }
      if (usable) {
        if (deviceInfo.apiAvailable('26.0.0')) { expect(on.systemMaterial === MaterialController.dialogMaterial(true)).assertTrue(); }
      }
    });

    it('maps_material_type_ids', 0, () => {
      expect(MaterialController.typeOf('immersive')).assertEqual(hdsMaterial.MaterialType.IMMERSIVE);
      expect(MaterialController.typeOf('none')).assertEqual(hdsMaterial.MaterialType.NONE);
      expect(MaterialController.typeOf('adaptive')).assertEqual(hdsMaterial.MaterialType.ADAPTIVE);
      expect(MaterialController.typeOf('whatever')).assertEqual(hdsMaterial.MaterialType.ADAPTIVE);
    });

    it('maps_material_level_ids', 0, () => {
      expect(MaterialController.levelOf('exquisite')).assertEqual(hdsMaterial.MaterialLevel.EXQUISITE);
      expect(MaterialController.levelOf('gentle')).assertEqual(hdsMaterial.MaterialLevel.GENTLE);
      expect(MaterialController.levelOf('smooth')).assertEqual(hdsMaterial.MaterialLevel.SMOOTH);
      expect(MaterialController.levelOf('adaptive')).assertEqual(hdsMaterial.MaterialLevel.ADAPTIVE);
      expect(MaterialController.levelOf('whatever')).assertEqual(hdsMaterial.MaterialLevel.ADAPTIVE);
    });

    it('material_levels_are_four_distinct_grades', 0, () => {
      // 沉浸光感四档（强/均衡/弱/系统自适应）必须是四个不同的枚举值。
      const exquisite: number = MaterialController.levelOf('exquisite');
      const gentle: number = MaterialController.levelOf('gentle');
      const smooth: number = MaterialController.levelOf('smooth');
      const adaptive: number = MaterialController.levelOf('adaptive');
      const unique: Set<number> = new Set<number>();
      unique.add(exquisite);
      unique.add(gentle);
      unique.add(smooth);
      unique.add(adaptive);
      expect(unique.size).assertEqual(4);
    });

    it('params_uses_none_when_immersive_is_off', 0, () => {
      const off = MaterialController.params('immersive', 'exquisite', false);
      expect(off.materialType).assertEqual(hdsMaterial.MaterialType.NONE);
      expect(off.materialLevel).assertEqual(MaterialController.lowCompute()
        ? hdsMaterial.MaterialLevel.ADAPTIVE : hdsMaterial.MaterialLevel.EXQUISITE);
    });

    it('params_keeps_the_selected_type_when_immersive_is_on', 0, () => {
      const on = MaterialController.params('immersive', 'smooth', true);
      expect(on.materialType).assertEqual(MaterialController.appMaterialOn()
        ? hdsMaterial.MaterialType.IMMERSIVE : hdsMaterial.MaterialType.NONE);
      expect(on.materialLevel).assertEqual(MaterialController.lowCompute()
        ? hdsMaterial.MaterialLevel.ADAPTIVE : hdsMaterial.MaterialLevel.SMOOTH);
    });

    it('glass_material_closes_with_empty_when_switched_off', 0, () => {
      // 关掉沉浸光感：能用材质时必须用 Material.empty 显式关闭（undefined 只是"恢复默认"，
      // 应用级 ENABLE 下会把默认材质放回来）；设备不支持 / 应用级 DISABLE 才给 undefined。
      const usable: boolean = MaterialController.materialUsable();
      const off: uiMaterial.Material | undefined = MaterialController.glassMaterial(false);
      // Material.empty 每次跨 ArkTS/Native 边界读取都可能得到不同的 JS 包装对象，
      // 不能用引用相等判断同一个平台哨兵值；这里只验证关闭分支是否按能力返回材质。
      expect(off !== undefined).assertEqual(usable);
      expect(off === undefined).assertEqual(!usable);
    });

    it('dialog_material_follows_switch_and_device_support', 0, () => {
      const usable: boolean = MaterialController.materialUsable();
      const off: uiMaterial.Material | undefined = MaterialController.dialogMaterial(false);
      const on: uiMaterial.Material | undefined = MaterialController.dialogMaterial(true);
      expect(off !== undefined).assertEqual(usable);
      expect(on === undefined).assertEqual(!usable);
      if (usable) {
        expect(on === MaterialController.dialogMaterial(true)).assertTrue();
      }
    });

    it('material_state_is_one_of_three_values', 0, () => {
      const state: WeiboMaterialRuntimeState = MaterialController.materialState();
      const known: boolean = state === WeiboMaterialRuntimeState.DEFAULT
        || state === WeiboMaterialRuntimeState.ENABLE
        || state === WeiboMaterialRuntimeState.DISABLE;
      expect(known).assertTrue();
    });

    it('global_material_level_is_one_of_three_grades', 0, () => {
      // 三档、只读：不存在 ADAPTIVE（那是 hdsMaterial 的档位），也没有 setMaterialLevel。
      const level: WeiboMaterialComputeLevel = MaterialController.globalLevel();
      const known: boolean = level === WeiboMaterialComputeLevel.EXQUISITE
        || level === WeiboMaterialComputeLevel.GENTLE
        || level === WeiboMaterialComputeLevel.SMOOTH;
      expect(known).assertTrue();
      // 三档之外没有第四档：ADAPTIVE 只存在于 hdsMaterial，uiMaterial 天然自适应、不可设置。
      const three: Set<number> = new Set<number>();
      three.add(WeiboMaterialComputeLevel.EXQUISITE);
      three.add(WeiboMaterialComputeLevel.GENTLE);
      three.add(WeiboMaterialComputeLevel.SMOOTH);
      expect(three.size).assertEqual(3);
    });

    it('params_clamps_hds_level_on_low_compute', 0, () => {
      // 文档 §5.4：低算力设备上强行 EXQUISITE / GENTLE 会卡顿发热，必须收敛到 ADAPTIVE。
      const params = MaterialController.params('immersive', 'exquisite', true);
      if (MaterialController.lowCompute()) {
        expect(params.materialLevel).assertEqual(hdsMaterial.MaterialLevel.ADAPTIVE);
      } else {
        expect(params.materialLevel).assertEqual(hdsMaterial.MaterialLevel.EXQUISITE);
      }
    });

    it('glass_interactive_falls_back_to_glass_when_light_is_off', 0, () => {
      // 光感反馈关掉（或设备没有 lightEffect 能力）时，应拿到与普通玻璃同一个材质实例。
      const plain: uiMaterial.Material | undefined = MaterialController.glassMaterial(true);
      const noLight: uiMaterial.Material | undefined = MaterialController.glassInteractiveMaterial(true, false);
      expect(noLight === plain).assertTrue();
    });

    it('glass_material_follows_device_support', 0, () => {
      // 开关打开时：能不能拿到材质须同时考虑设备支持及应用级 DISABLE，
      // 避免出现"设了 systemMaterial 却静默无效"的假成功。
      const material: uiMaterial.Material | undefined = MaterialController.glassMaterial(true);
      expect(material === undefined).assertEqual(!MaterialController.materialUsable());
    });
  });
}
