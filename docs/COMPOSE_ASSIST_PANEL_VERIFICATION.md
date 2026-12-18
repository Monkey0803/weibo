# 编辑辅助面板自动分页与材质验证

日期：2026-12-11。

## 行为与复用

添加话题和提及用户继续共用 `ComposeAssistPanel`、`AppSearch`、`AppVirtualPagedList` 与 `SocialUserRow`。删除底部手动加载更多按钮，沿用列表末尾三条的预取入口；不新建滚动监听，不改变其他列表。

`ComposeAssistViewModel.loadMore()` 只接受有效搜索上下文、有已有内容、有下一页且非加载/失败/登录失效的续页请求。初次读取和显式重试仍复用原 `load()`，保留串行请求、同 ID 去重、原服务端顺序及20页上限。分页失败保留已有内容、暂停预取；重试请求相同页。新关键词、关闭、账号/会话变化使旧上下文失效。首次加载显示原提示，续页加载/失败/重试出现在列表底部；保留手动插入话题与登录入口。

## 材质与兼容

- `AppSheet.glassSurface` 默认 `false`，既有调用继续使用弹窗原配方；仅话题、用户选择入口传入 `true`，复用 `MaterialController.glassMaterial()` 的 ULTRA_THIN 配方。
- `MaterialController.sheetGlassActive()` 统一检查开关、SDK、设备/应用能力以及材质实际构造结果。可用时内容透明，子 `AppSearch`/`SocialUserRow` 以默认关闭的 `inheritMaterial` 选项继承底色和系统前景色，不重复挂载系统材质。搜索框保持正文44vp最小尺寸；按压反馈保留。
- 关闭总开关、不支持或构造失败时保留原普通背景与颜色。没有伪造设备能力、增加模拟光感或修改 SDK/签名配置。
- 发布页将本次打开的材质选择保留到 `onDismiss`；`onClosing` 仍可清理业务查询，但不提前切换宿主配方。表情和附件预览继续使用原配方。
- 已检查其他 `AppSheet` 调用、外壳标题搜索、社交列表用户行，默认参数保持原行为。

## 验证记录

- 编辑辅助宿主28/28通过；新增话题和用户各自串行续页/去重/结束、分页失败保留内容与相同页重试，以及关闭、换词、会话失效和20页上限用例。使用受控 Repository，不代表真实服务端全部场景。
- 最终主 HAP 构建通过（5s982ms）；UI 检查器自测及全量检查通过；代码范围及补充测试审查通过。原生专项最终结果见下方。
- 工作区并行存在表情分类组件和小图加载调整，本次不回滚、不提交这些改动。临时验收入口只用于原生挂载实际公共组件，不进入本次产品源码提交。

## 原生验收与边界

API26、OpenHarmony 7.0.0.105 的专用 `Codex_Compose_QA` 模拟器（127.0.0.1:15557）挂载实际公共组件，以注入 Repository 验证分页：两种面板首屏1条自动补第2页至19条，滚动补第3页至37条，每页请求一次、无重叠。两种面板分页失败均保留1条结果，等待不自动重试，手动重试相同第2页后增至19条。旧词6.5秒迟到响应未覆盖新词结果。

当前模拟器实际探测 `componentApiAvailable=true`、`materialUsable=true`、`globalLevel=0`（EXQUISITE）。开启时 `sheetGlassActive=true`，实际原生材质模糊透出背景色块；关闭时恢复实色，原开关已复原，原生关闭后收到 DISMISSED。没有强制能力值或用图片模拟材质。临时测试 Ability/页面配置已逐字节恢复，临时页面已移除。

真实公开读取已尝试，但话题与用户均失败，用户搜索返回 HTTP432；本轮未验证真实服务端结果分页，也未触发发布、关注等写操作。USB真机离线；真机光感、关闭动画逐帧、深色/大字体/宽屏完整矩阵仍未验。模拟器结果不能替代真机验收。

原始截图、分页轨迹与测试日志位于本地 `test_data_20261211_assist_paging_material/`，详见其 `native-verification.md`。首次原生专项43/44通过，唯一失败来自 Native Material.empty 包装对象引用恒等断言；已改为能力与关闭分支存在性检查，未改变产品行为。

最终原生专项 `ComposeEditing,MaterialController` **44/44通过**，Failure/Error/Ignore=0，报告码均为0。干净测试HAP SHA256为 `c3417e0bdf13b7f660fedb92a813d2ee27189a5bea5cdbf397344cdee820bf6e`，日志见 `native-tests.log`；首次失败日志保留为 `native-tests-first.log`。

## 提交边界

本轮构建、原生测试与视觉结果均针对当前工作区。最终精确提交审查发现，工作区已有尚未提交的 `AppVirtualPagedList.itemContent` 接口迁移（旧三参数改为 `RepeatItem<string>`）及调用方迁移；本次两个面板使用当前接口。HEAD 中尚有不一致调用，不能把工作区构建结果解释为 HEAD 加本次独立补丁已通过。为保留其他任务所有权，本轮不提交公共接口迁移，也不生成与已验证源码不同的旧接口实现；本次改动保留在工作区，暂存区已清空。本轮未推送。
