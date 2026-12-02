# Repository 业务拆分验证

日期：2026-12-02。对应[代码组织指南](CODE_ORGANIZATION.md#存量渐进治理清单)第四项，基线为 `d7f0431`。

## 职责与兼容边界

| 入口 | 职责 |
| --- | --- |
| `WeiboRepository` | 原构造器、27 个公开方法及 `weiboRepository` 单例；布尔评论兼容包装与跨业务写结果核实 |
| `WeiboSessionRepository` | Cookie 刷新后读取配置、会话解析 |
| `WeiboPostRepository` | 时间线、检索、详情/长文、原始互动快照、用户微博、转发列表、热搜，以及点赞/收藏/删除/转发 |
| `WeiboCommentRepository` | 热评/基础评论回退、回复列表及评论写回执 |
| `WeiboUserRepository` | 用户摘要/详情补充、关注/粉丝列表、关注写操作 |
| `WeiboNotificationRepository` | 通知候选回退、提及双源合并、未读数量 |
| `WeiboDirectMessageRepository` | 私信会话、消息历史及发送回执 |
| `WeiboPublishRepository` | 图片准备与移动/桌面上传解析、发布回执 |
| `WeiboRepositoryContext` | 每个门面的共享客户端、互动 Store、写保护与 mutation/脱敏诊断公共实现 |

业务仓库通过组合使用 Context，不继承另一个大仓库、不反向依赖门面或 ViewModel，也不新增全局实例。默认客户端、互动状态和写保护继续复用既有单例；传入自定义实例时同样共享，不在各子仓库创建副本。现有调用方不需要改导入、构造器参数或方法签名。

请求 URL、参数编码、referer、候选顺序、评论回退条件、分页与合并优先级、长文 fallback、错误元数据及解析失败策略保留。共享互动读取版本仍在请求前取得，写结果核实仍读取服务端原值；`createComment` 和 `verifyWrite` 保持门面的 public 方法动态派发，兼容已有继承替身。

写操作继续由原 `WriteOperationGuard` 处理账号/会话代次、并发防重、结果不明、核实票据和重放回执。图片上传保留既有准备后的会话检查及格式分流，不扩大自动重试或改变保护语义。会话刷新回调、上传准备接口仅在业务仓库提供窄测试注入边界，默认仍调用 `WeiboSession.refresh` 和 `composeImageUploadService`。

## 行为测试

新增并在 `List.test.ets` 注册 `WeiboRepositoryComposition.test.ets`，共 25 项。复用 `TestResultQueue` / `TestPendingResult`、既有模型、请求策略、Parser 和真实写保护/互动 Store，客户端仅返回合成的受控响应，不发送真实请求。

覆盖会话刷新顺序与字符串 ID；微博/检索/用户微博/转发/热搜路由；长文 fallback；评论首屏回退、网络/非首屏停止回退、游标与回复 referer；用户补充失败保留摘要；通知回退与提及合并；私信游标；跨业务错误元数据与解析失败；写方向/回执/缺失回执；兼容包装的继承派发；共享写保护、并发与迟到响应；实际账号字段切换、旧账号核实不发请求；评论/私信/发布/关注核实及一次性票据；上传格式分流、失败与准备期间会话变化。

逐方法对照迁移前实现，除 Context 字段访问、类名和上述窄注入入口外保持一致；构造器及 27 个公开方法签名/默认参数一致。只读代码审查通过，补强了使用有效旧账号 writeKey 的核实断言。

## 验证与边界

使用 `git archive` 创建隔离候选，仅叠加本次九份 Repository 文件、组合测试及注册；复用原依赖、工程 SDK 和本机已有签名。其他工作区的图片缓存、UI、模型或解析修改不进入候选。本次没有修改页面、视觉资源或 UI 规则，无新增视觉验收要求。

| 检查 | 结果 |
| --- | --- |
| 隔离候选主 HAP | BUILD SUCCESSFUL |
| 隔离候选 ohosTest HAP | BUILD SUCCESSFUL |
| 主机侧受控回归 | 110/110 通过：组合、写保护、互动同步、三个请求策略及三个 Parser 套件；以原门面替换候选门面后同样 110/110，平台接口由临时主机适配器替换，不能代替原生执行 |
| 原生新增组合套件 | 25/25 通过，Failure 0、Error 0、Ignore 0；API 26 手机模拟器专用实例，HDC 目标 `127.0.0.1:5555` |
| 原生相关回归 | 请求策略 14+2+3、私信 Parser 4、通知 Parser 8，共 31/31 通过；结合新增组合套件，本次有完整报告的原生用例共 56 项，全部通过。写保护和通用 Parser 单独重跑也曾在套件启动前收到 Ability 意外销毁，未计为通过 |
| 原生完整注册入口 | 共 391 项，执行到既有 `PostInteractionSync.second_click_after_five_seconds_sends_destroy_and_never_repeats_create` 时 TestAbility 意外销毁；增加 `aa test -w 120000` 后仍复现；显式 force-stop 清理旧进程后也未取得完整结果，无最终全套报告，不计为全套通过 |
| 差异与链接 | 32 处本地链接/锚点与路径、测试注册、源码与候选一致性、公开签名/默认值及 `git diff --check` 检查通过 |

原生首轮在首项用例触发 Web 引擎初始化后，TestAbility 意外结束，无完整测试结果。会话测试改为注入受控刷新，默认平台刷新未变；第二轮执行到既有五秒等待用例时 Ability 再次结束，随后显式增加 `aa test` 等待时间仍复现。该完整入口阻塞的根因尚未确认；不修改既有用例、应用行为或测试框架绕过它。改为逐套执行本次影响范围的原生回归，失败与最终报告分别保留，不将启动或部分执行计为通过。

本机日志位于 `test_data_20261202_repository_governance/`，不进入源码提交；临时主机适配器和隔离构建不进入工程。不执行真实账号写操作、真实网络功能验收或真机验收。构建、受控测试与真实服务端能力分别记录，组织拆分不宣称扩大业务能力。

## 后续完整原生复验（2026-12-02）

已定位锁屏窗口显示失败导致本轮 TestAbility 销毁，并修复测试启动时序；后续提交候选完整原生回归连续两次 454/454 通过，见[完整回归记录](NATIVE_REGRESSION_VERIFICATION.md)。上述旧轮次结果保留为历史快照；本次仅关闭完整默认原生测试入口的未验项，不替代真实网络、实际媒体交互、视觉矩阵或真机验收。
