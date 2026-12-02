# 账号协调与外壳职责治理验证

日期：2026-12-02。对应[代码组织指南](CODE_ORGANIZATION.md#存量渐进治理清单)第五项，基线 `0145975`。

## 职责及兼容边界

- `AuthViewModel` 保留账号操作互斥、探测 sequence、可观察身份/状态、增删/切换/退出与失败回滚。原构造器前三参数和所有调用入口兼容，第四个可选协调器用于受控测试；默认通过 `VideoProgressAccountTarget` 复用原第三参数实例。
- `viewmodel/AuthAccountCoordinator` 是跨 ViewModel 传播账号变化的组装点：转换开始仍先搜索失效、再进度 writer 失效；确认身份仍先进度、首页、搜索，再清空通知/私信并按登录状态刷新未读。身份清空前后的赋值顺序保留。
- 账号协调器默认复用原首页、搜索、通知和私信实例，经最小接口可替换。没有新增全局协调器、ViewModel 或账号缓存；凭据与转换队列仍由 `AccountManager`、`WeiboSession` 及既有安全存储维护，未改它们的实现。
- `Index` 保留原生弹层选项/Builder/UIContext 适配、presenter 注册/解除，以及原有生命周期入口。`service/shell/NoticePresentation` 只管理本外壳通知的代次、句柄、一次性操作与定时器；`NoticeCallbacks` 为 ArkTS 显式接口适配，调度接口允许无真实等待测试。
- 通知替换/卸载仍取消当前定时器并关闭当前句柄；迟到 open 关闭自己的句柄；过时代次不能触发操作、fallback 或关闭新通知。原生关闭/打开失败的日志和当前请求 fallback 保留，操作仍在关闭后调用。

账号变化顺序、异步 await/失败回滚及资源清理按迁移前源码逐项核对。`Index.rootTitleOptions` 起的全部渲染/路由/窄宽屏 Builder 与修改前逐字一致；`aboutToAppear` / `aboutToDisappear` 逐字一致。共享 `NavPathStack`、页签、返回位置、ScrollerRegistry、首页偏移保存、窗口断点锁、全局窗口订阅所有权和防窥/握姿/tabbar 清理入口未迁移或重建。

服务目录仅新增 `service/shell/` 承载实际独立出的通知生命周期；跨 ViewModel 协调仍放在 `viewmodel/`，避免服务反向依赖 ViewModel。未批量移动既有服务或建立空层级。

## 行为测试

新增两套 Hypium 测试并在 `List.test.ets` 注册，共 26 项，复用 `TestResultQueue` / `TestPendingResult`、既有模型、真实 Auth 流程与通知生命周期实现。

| 套件 | 数量 | 覆盖 |
| --- | --- | --- |
| `AuthCoordination` | 13 | 传播顺序、账号摘要副本、登录/访客与未读、最新探测优先、网络失败与登录失效、退出丢弃迟到登录、转换互斥、切换失败回滚、错身份移除、激活失败、添加/取消/删除与失败恢复、迟到未读完成 |
| `NoticePresentation` | 13 | 句柄/时长/定时器、替换与卸载时迟到 open、旧/当前 disappear、一次性操作及关闭先后、无操作回调、超时与过时 timer、当前/迟到失败 fallback、关闭失败后的失效与清理 |

只读代码审查通过。ArkTS 编译要求显式实现接口，已用窄适配类替代结构赋值/方法对象字面量；仅改变适配写法，不改变业务流程。

## 验证结果

隔离候选基于 `git archive`，仅叠加本次源码、两套测试及注册。`Index` 从 HEAD 应用同一通知提取转换，排除工作区既有的刷新按钮/滚动复位改动；其他图片缓存、UI、模型及解析改动不进入候选。使用工程原 SDK、依赖及本机已有签名。

| 检查 | 结果 |
| --- | --- |
| 主 HAP / ohosTest HAP | 均 BUILD SUCCESSFUL |
| 新增原生 Hypium | 26/26，Failure 0、Error 0、Ignore 0；API 26 专用手机模拟器，HDC `127.0.0.1:5555` |
| 相关原生回归 | 48/48：AccountSafety、Feed/Search ViewModel、AdaptiveLayoutMetrics、ListMergeBehavior，及 FollowupP2Safety 的三个账号/搜索用例、VideoProgressStorage 的原三参数 Auth 进度注入兼容用例 |
| 主机侧受控测试 | 新增 26/26；平台导入由临时主机适配器替换，不代替原生结果 |
| UI 静态检查 | 隔离候选与完整工作区的自测、全量检查通过；候选 154、工作区 170 个 ArkTS 文件，均 110 项尺寸资源 |
| 差异/兼容/文档 | 源码与候选、混合文件提交范围、测试注册、链接/锚点、`git diff --check` 于提交前核对 |

共 74 项原生用例有完整通过报告。完整注册入口共 417 项，仍在既有 `PostInteractionSync.second_click_after_five_seconds_sends_destroy_and_never_repeats_create` 处遇到 TestAbility 意外销毁；另一次 80 项扩大回归在原生图片解码用例中断，69 项进度扩大回归亦无最终报告。未改旧测试或框架绕过失败，均不计为通过；其原因尚未确认，不能声称完整原生回归通过。

## 原生界面与未验范围

本次没有改变布局、文字、尺寸、主题或窗口/导航模型。API 26 默认手机窗口/字号/浅色下已查看首页外壳、设置及隐私二级页，系统返回仍处于设置页，设置文本边界与进入前一致；首页接口内容不可用，未验真实长列表返回。实际截图及未验项目见 [UI_ACCEPTANCE.md](UI_ACCEPTANCE.md)。源码一致性与受控测试不能代替真实多账号 Cookie 切换、长列表返回位置、系统弹层、宽屏/字号/主题矩阵和设备传感器验收。

本机日志、截图诊断及摘要位于 `test_data_20261202_auth_shell_governance/`，不纳入源码提交。没有执行真实账号写操作，不修改无关工作区内容；仅停止本任务使用的专用模拟器，不推送。

## 后续完整原生复验（2026-12-02）

已定位锁屏窗口显示失败导致本轮 TestAbility 销毁，并修复测试启动时序；后续提交候选完整原生回归连续两次 454/454 通过，见[完整回归记录](NATIVE_REGRESSION_VERIFICATION.md)。上述旧轮次结果保留为历史快照；本次仅关闭完整默认原生测试入口的未验项，不替代真实网络、实际媒体交互、视觉矩阵或真机验收。
