# 功能图标与按钮验收证据

2026-12-11，本机 API 26 模拟器。说明与边界见 [验证记录](../docs/ICON_ACTIONS_VERIFICATION.md)。

- `matrix-manifest.json` / `matrix-run.txt`：38 个受控展示场景，文件名包含宽度、字号、主题、语言；不是全组合覆盖。
- `final-event-results.json`、`final-event-run.txt`、`final-menu-run.txt`：真实公共组件连接本地计数，验证点击、禁用、加载和菜单选中/危险项；不调用真实业务写操作。
- `gesture-*`：媒体预览同构父手势下的重试事件隔离。
- `accounts-*-final-scrolled.*` / `thread-*-final.*`：账户与新消息窄屏大字修复后的定向证据。
- `mine-*-matrix.*`：最后管理账户换行修复前的矩阵截图；最终我的页以 `profile-final-*` 命名的补验为准。
- `application-build.txt`：最后应用源码构建。`package-inspection-before-profile-layout.json` 是最终我的页布局调整前的包检查，SHA 仅对应当时包，非最终 HAP；该布局调整未改变图标导入。

账户为内存假数据；我的页测试副本仅屏蔽出现时网络加载；私信头部为同构受控布局。截图只证明展示。临时入口不交付到正式应用。实际读屏播报、真实接口写操作及真机材质未验。
