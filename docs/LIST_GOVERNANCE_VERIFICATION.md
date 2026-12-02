# 列表依赖注入与行为测试验证

日期：2026-12-02。对应 [代码组织指南](CODE_ORGANIZATION.md#存量渐进治理清单)第一项。

## 实施与规则落实

- `DirectMessageListViewModel`、`DirectMessageThreadViewModel`、`NotificationCenterViewModel`、`SocialListViewModel` 各自定义最小 Repository 接口，通过构造器注入，默认继续使用 `weiboRepository`。已有方法、共享实例、页面构造方式不变；未新增请求链路或网络依赖。
- 复用 `FeedViewModel` 的接口/构造器模式与延迟响应测试方式。新增测试共用 `TestResultQueue`，显式完成 Promise，不依赖网络或定时等待；四个套件均在 `List.test.ets` 注册。
- 私信会话 reload 时重置 `loadingOlder`，修复旧历史请求被序号校验丢弃后阻塞后续分页的问题；增加账号 reload、旧历史完成、新游标分页的回归用例。
- 社交列表原有工作区中的请求序号、分页错误状态及保序去重，与本次行为测试直接相关，纳入候选验证范围；其他 UI、互动、解析及测试重排等已有改动保留。测试入口提交范围仅包含新增四套注册。
- 已核对四个 ViewModel 的页面和 Auth 调用方，保持现有账号 clear/invalidate、目标切换和默认实例契约。此次没有新增全局账号协调机制，也没有调整 UI 或自动播放策略。
- 遵循当前 AGENTS、ARKTS_SPEC、代码组织指南及工程导航；完成只读代码评审并落实上述历史分页修复。

## 新增行为用例

| 套件 | 数量 | 覆盖 |
| --- | --- | --- |
| DirectMessageListViewModel | 6 | 初次空结果/登录失败、按用户去重、分页防并发与原游标重试、刷新乱序、切换账号及 clear 后迟到响应、刷新失败保留内容 |
| DirectMessageThreadViewModel | 8 | 空结果/失败、会话与账号切换、历史页前插去重和重试、reload 释放旧分页状态、发送失败保留草稿、服务端成功追加、防重复发送与结果不明不自动重发、invalidate 后迟到历史/发送 |
| NotificationCenterViewModel | 7 | 列表与未读并行加载、失败保留未读数、空结果/登录失败、分类切换、账号变化同时屏蔽旧列表与未读、分页原页码/游标重试与去重、刷新/clear 后迟到响应 |
| SocialListViewModel | 5 | 目标与关注/粉丝参数、空结果/失败、相同条件 reload 乱序、目标/筛选切换、分页失败保留列表与原页码重试、刷新隔离旧分页 |

## 环境与验证结果

候选基于 `16fbffe` 的隔离源码副本，加本次四个 ViewModel、五个测试文件及基线测试入口的四套新增注册。安装的仅为本地 API 26 手机模拟器（`127.0.0.1:5557`）测试包与配套主包；未操作真实账号或真实私信。

| 验证 | 结果与边界 |
| --- | --- |
| 完整工作区首次 ohosTest 构建 | 失败：其他改动中的 `PostInteractionViewModel` 两处及 `DetailViewModel` 一处结构类型诊断；未为本次任务改动这些文件，不以隔离候选结果替代完整工作区结果 |
| 隔离候选主 HAP | BUILD SUCCESSFUL |
| 隔离候选 ohosTest HAP | BUILD SUCCESSFUL；使用工程既有 SDK、依赖及本机签名，未改包名/权限/版本 |
| 原生 Hypium 全量回归 | Tests run 306，Pass 306，Failure 0，Error 0，Ignore 0；其中新增 26 项全部执行 |
| 代码评审 | 无阻塞问题；历史分页 loading 状态问题修复并补测后复查通过 |
| UI 检查器 | 自测、全量检查通过；工作区末次检查 152 个 ArkTS 文件、110 个尺寸资源，仅为静态检查结果 |
| 差异与注册检查 | `git diff --check` 通过，四个新增套件均导入并调用 |

环境处理：首次构建受 shell 的无效 `DEVECO_SDK_HOME` 阻塞，命令级覆盖为本机已安装 SDK 后继续；隔离副本最初以外部符号链接共享依赖，测试启动报告 Hypium record 缺失，改为复制现有依赖到副本并重建后原生回归通过。以上处理不改变工程跟踪配置或依赖版本。

本机证据目录为 `test_data_20261202_list_governance/`，包含 `hypium.log`、`test-build.log`、`main-build.log`，不纳入源码提交。

未执行真实通知、私信收发、关注/粉丝接口联调或真机验收。受控仓库测试证明 ViewModel 状态与调用契约，不证明服务端可用性。此次未修改 UI，不重新进行视觉截图验收。

## 提交状态

首次提交检查因 `codex/image-cache-experience` 未配置上游而停止，未修改该分支的跟踪配置。随后按用户明确要求切换到指向相同基线的 `main`，保留工作区文件；`git pull --ff-only` 确认已为最新。列表治理作为独立本地提交记录于 `main`，其他改动继续留在工作区，不推送。
