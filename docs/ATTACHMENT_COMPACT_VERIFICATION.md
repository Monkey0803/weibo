# 附件删除按钮紧凑背景验证

日期：2026-12-11。

## 改动与复用

附件缩略图删除按钮原有背景铺满44vp点击区，遮挡图片较多。本轮扩展现有 `AppIconButton.surfaceSize`，该调用使用28vp圆形背板，仍复用 `hm_preview_control`、白色 Keyline 图标、字形阴影和包含图片序号的读屏名称。原生按钮及外层命中区保持44vp，删除回调、禁用态和阻止触摸穿透逻辑保持原有实现。

已检索全部 `surfaceColor` 调用，只有附件缩略图显式启用；其余默认透明按钮、`GlassIconButton` 及附件预览按钮继续沿用原有参数。新媒体背景尺寸仅在 `float.json` 维护，并登记于尺寸例外和 UI 规范。

## 本轮检查

- 本机 DevEco SDK，主 entry HAP 构建 `BUILD SUCCESSFUL`；日志：`test_data_20261211_attachment_compact/main-build.txt`。
- UI 检查器自测、全量检查通过：200个 ArkTS 文件、114个尺寸资源；`git diff --check` 通过。
- 独立代码审查未发现阻断问题，检查普通、玻璃、阴影、禁用、触控和无障碍调用路径。
- 隔离工程受控测试 HAP 构建 `BUILD SUCCESSFUL`；日志：`test_data_20261211_attachment_compact/fixture-build-final.txt`。初次测试页引用不存在的颜色资源，修正为既有 `hm_card_bg` 后通过；失败日志保留为 `fixture-build.txt`。测试包编译通过不代表测试执行通过。
- 仅展示变化，不增加与布局实现重复的业务单元测试；上述结果不代表原生视觉或真实相册/上传验收。

## 原生验收

独占 Codex_Compose_QA 模拟器（HDC端口15561）已安装主HAP，但原生层级显示 `ScreenLockRootComponent` 锁屏；遵循工程规则未自动解锁，停止可见验收。层级证据保存在 `test_data_20261211_attachment_compact/`。本轮小圆背景截图、44vp透明边缘删除及禁用交互均未完成，不用历史截图替代。

真实相册、上传、发布、真机材质与性能未验。仅修改展示，未执行真实业务写操作。保留其他工作区改动，本轮未提交、未推送。
