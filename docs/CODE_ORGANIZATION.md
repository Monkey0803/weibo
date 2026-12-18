# 微澜代码组织指南与渐进治理

本指南提供代码归属、拆分示例与存量治理入口。代码组织的强制约束见 [AGENTS.md：代码组织与依赖边界](../AGENTS.md#代码组织与依赖边界)、[架构、状态与导航](../AGENTS.md#架构状态与导航)及[代码复用与同类问题排查](../AGENTS.md#代码复用与同类问题排查)。工程操作参考 [AGENT.md](../AGENT.md)。

下文“当前”指 2026-12-02 编写时检查的工作区源码，包含本地改动，不代表已提交版本或运行验收结果。治理表记录后续建议与实际进度；第一项实施及验证见 [列表依赖注入验证](LIST_GOVERNANCE_VERIFICATION.md)，第二项见 [列表公共合并验证](LIST_MERGE_VERIFICATION.md)。

## 目录职责与放置参考

下表路径以 `entry/src/main/ets/` 为起点；示例表示定位入口，并非宣称整个文件已满足全部组织目标。

| 目录 | 主要职责 | 当前参考 |
| --- | --- | --- |
| `entryability/` | 应用与窗口生命周期、平台入口 | `EntryAbility.ets` |
| `pages/` | 应用入口、外壳与路由组装 | `Index.ets`、`IndexTitleStyle.ets` |
| `views/` | 业务页面展示及业务专用子组件 | `DetailPageView.ets`、`WeiboPostCard.ets` |
| `viewmodel/` | 可观察状态、请求流程与业务事件 | `FeedViewModel.ets`、`SearchViewModel.ets` |
| `service/` | Repository、传输、解析、存储、平台适配及纯业务策略 | `WeiboRepository.ets`、`WeiboHttpClient.ets`、`PostTimelineSorter.ets` |
| `model/` | 业务数据、结果类型、共享状态模型及路由参数 | `WeiboModels.ets`、`AccountModels.ets` |
| `common/components/` | 跨业务复用的 UI 组件 | `AppUnreadBadge.ets`、`AppVirtualPagedList.ets` |
| `common/styles/`、`common/modifiers/` | 文字和视觉角色、组件属性修饰 | `AppVisualStyles.ets`、`SystemMaterialModifiers.ets` |
| `common/constants/` | 用途明确的逻辑常量 | `RouterConstants.ets`、`VideoProgressConstants.ets` |

`ResponsiveContent` 仍位于 `views/`；图标公共实现已移至 `common/components/AppIcon`，原 `views/AppIcon` 保留兼容转导出。功能图标语义标识位于 `common/constants/AppIconName`，不依赖展示组件。Keyline 实现由共享外部模块 `../HAR/keyline-icons` 提供，微澜不维护模块副本。目录表不要求立即搬迁其他历史组件。 `AppIconButton` 统一纯图标操作的点击、禁用及无障碍行为，`GlassIconButton` 为其兼容样式入口；`AppActionLabel` 仅提供原生图文按钮展示，不接管业务事件。

依赖方向及展示层读取已有共享服务状态的边界以 [架构规则](../AGENTS.md#架构状态与导航)为准。上表不是“相邻层必须逐层转发”的要求，也不要求为纯展示事件增加空壳 ViewModel。

## 放置与拆分示例

### 从一个功能决定代码归属

以通知列表为例，分类切换和加载过程由 ViewModel 管理，接口候选路径由请求策略表达，原始响应由 Parser 转换，页面消费状态。可对照 `NotificationCenterViewModel`、`NotificationRequestPolicy`、`WeiboNotificationParser` 与 `NotificationCenterPageView`；通知实现位于 `WeiboNotificationRepository`，现有调用方仍通过兼容门面 `WeiboRepository` 访问。

业务卡片如 `WeiboPostCard` 留在业务展示目录。角标等跨业务视觉能力复用 `AppUnreadBadge`，尺寸和文字角色继续沿用 [UI 规范](UI_SPEC.md)，代码组织调整不产生另一套视觉规则。

### 最小接口与构造器注入

现有 [FeedViewModel](../entry/src/main/ets/viewmodel/FeedViewModel.ets) 已提供 `FeedRepository`：只暴露该 ViewModel 消费的 `feed` 方法，构造器默认接收 `weiboRepository`。对应 [FeedViewModel 测试](../entry/src/ohosTest/ets/test/FeedViewModel.test.ets)用 `FeedTestRepository` 和 `FeedTestDeferred` 控制响应内容及完成顺序。

为私信等模块补齐同类边界时，可沿用这一方式表达其实际使用的方法，而不是把整个 `WeiboRepository` 的全部方法复制进接口。具体实现通过结构化类型满足接口，无需从服务层导入 ViewModel 中的接口；出现真正共享需求时再选择职责明确的独立契约位置。

### 从复杂组件中识别独立职责

`AppVideoPlayer` 已把时间格式、会话判断和 Slider 判定等纯策略移到 `service/VideoPlaybackPolicy.ets`，测试直接导入策略文件；组件继续导出原有策略符号，兼容旧入口。`VideoFullscreenSession` 管理可观察的阶段、回调会话及交接状态；`VideoProgressBinding` 管理本实例的进度绑定、初始化代次及恢复等待和定时器。

组件保留渲染与原生事件适配，继续持有两个 VideoController、窗口方向/系统栏/布局令牌，以及控制栏与播放迁移定时器。通过输入值和窄回调协作，不把整个组件实例传给服务。实施与验证边界见 [播放器治理验证](VIDEO_PLAYER_GOVERNANCE_VERIFICATION.md)。

拆分前可用三个问题判断收益：这段代码能否独立描述行为、是否因不同原因变化、状态与资源是否有单独的生命周期。仅把方法移到另一个大文件、再传入整个组件实例，通常无法减少职责耦合。

### 从 Repository 中拆出业务实现

`WeiboRepository` 保留原构造器、27 个公开方法及 `weiboRepository` 单例；会话、微博、评论、用户、通知、私信和发布上传分别委托给 `WeiboSessionRepository`、`WeiboPostRepository`、`WeiboCommentRepository`、`WeiboUserRepository`、`WeiboNotificationRepository`、`WeiboDirectMessageRepository`、`WeiboPublishRepository`。

每个门面创建一个 `WeiboRepositoryContext`，显式共享原客户端、互动状态和写保护实例。业务仓库依赖 Context 和现有策略/Parser，不依赖门面或 ViewModel；不新增全局仓库实例。跨业务 `verifyWrite` 及布尔评论兼容包装仍由门面协调，保留 public 方法动态派发。会话刷新和上传准备仅在对应业务仓库提供窄测试边界，默认复用原平台能力。实施和验证范围见 [Repository 治理记录](REPOSITORY_GOVERNANCE_VERIFICATION.md)。

### 账号变化与外壳资源分别归属

`AuthViewModel` 保留账号操作互斥、探测代次、显示状态与失败回滚；`viewmodel/AuthAccountCoordinator.ets` 作为跨 ViewModel 协调的组装点，按原顺序向进度、首页、搜索、通知和私信传播账号变化。默认复用现有实例，原第三参数注入的进度服务通过显式适配器继续生效，不把 ViewModel 依赖移到底层服务。

`Index` 保留共享 `NavPathStack`、页签、路由、标题和窄宽屏 Builder、原生弹层选项及生命周期入口。`service/shell/NoticePresentation.ets` 只管理外壳通知的代次、一次性操作、句柄和定时器，经窄端口调用原生适配；外壳卸载时仍解除 presenter 并释放本实例通知。`service/shell/` 是此次出现的实际职责边界，不要求搬迁其他服务或建立空目录。验证与未验范围见 [账号与外壳治理记录](AUTH_SHELL_GOVERNANCE_VERIFICATION.md)。

### 从重复逻辑中识别公共能力

`FeedViewModel.merge` 与 `SearchViewModel.merge` 已复用 `service/ListMerge.ets` 的 `appendUnique`：保留已有列表（包括原有重复项），新页按键保序追加，重复键保留先出现的对象。私信历史和发送采用 `concatUnique`，对两批消息整体去重；参数先后分别表达历史前插和发送追加。私信会话仍按 `user.id` 合并。

关注、用户主页和转发列表继续通过 `PostTimelineSorter` 排序；搜索的筛选、实时排序及有界批次，通知的分页元数据仍由原调用方维护。无新增项时的时间线引用保留沿用提取前工作区行为。Parser 的空 ID 过滤和原始字段解析保持独立，不因共享合并策略而统一。验证与范围见 [公共合并验证](LIST_MERGE_VERIFICATION.md)。

## 存量渐进治理清单

以下顺序用于规划后续相关需求，完成情况以状态列及对应验证记录为准，不要求一次性迁移。开始某项时重新检查实际源码；完成后更新本表及工程导航，记录验证证据。

| 顺序与入口 | 目标 | 兼容边界 | 验证重点 | 状态 |
| --- | --- | --- | --- | --- |
| 1. `DirectMessageListViewModel`、`DirectMessageThreadViewModel`、`NotificationCenterViewModel`、`SocialListViewModel` | 补齐最小数据访问接口、构造器注入与受控响应测试 | 保留默认实例、对外方法与现有账号失效语义 | 迟到响应、账号切换、分页失败保留内容；私信发送失败保留草稿及防重复提交 | 已实施，见[验证记录](LIST_GOVERNANCE_VERIFICATION.md) |
| 2. Feed、Search 及其他列表的合并方法 | 提取经调用方核对的稳定去重逻辑 | 保持排序、同 ID 更新策略、游标推进及追加/前插方向；不强建分页基类 | 页内/跨页重复、顺序不变、无新增数据、刷新与旧分页交错 | 已实施，见[验证记录](LIST_MERGE_VERIFICATION.md) |
| 3. `AppVideoPlayer` | 先分离纯策略，再整理全屏和进度恢复职责 | 保持组件参数、自动播放策略、播放协调与资源所有权 | 时间格式与状态转换、快速全屏进出、迟到回调、离开释放、跨入口进度；UI 部分按影响范围验收 | 已拆分，见[验证及未验项](VIDEO_PLAYER_GOVERNANCE_VERIFICATION.md) |
| 4. `WeiboRepository` | 按会话、微博、用户、通知和私信等业务逐步分离实现 | 保留门面及调用方签名，复用 HTTP、Parser、诊断和写操作保护 | 请求参数、错误分类、解析失败、会话失效、写操作防重与待核实流程 | 已按业务拆分，见[验证记录](REPOSITORY_GOVERNANCE_VERIFICATION.md) |
| 5. `AuthViewModel`、`Index` 及服务目录 | 明确账号变化协调与外壳展示的所有者，再按职责细分目录 | 复用共享状态及会话代次，保留共享导航栈、返回位置与全局订阅所有权 | 登录/切换/退出失效传播、未读刷新、返回和滚动恢复、窄宽屏外壳与通知展示 | 已拆分，见[验证与未验项](AUTH_SHELL_GOVERNANCE_VERIFICATION.md) |

以上为结构治理，不改变功能验收标准。真实网络、构建、测试和设备结果分别记录，参考 [当前状态](CURRENT_STATUS.md)及[验证要求](../AGENTS.md#测试文档与交付证据)。

## 修改时的评审参考

评审可按以下问题核对，并回到对应强制规则判断：

- 新增代码的归属是否清晰，是否复用了现有能力；调整后的 import 是否引入反向依赖或循环？
- 数据访问能否用受控响应替换，接口是否仅描述使用方需要的能力？
- 拆分是否减少了独立职责耦合，资源创建、失效和释放的所有者是否仍清楚？
- 公共逻辑的调用方差异是否验证，异步与账号边界是否有行为测试？
- 测试是否按现有入口注册，导航和治理记录是否随实际迁移更新？

测试组织与注册入口见 [AGENT.md 的测试导航](../AGENT.md#按任务定位实现)；本指南不引入新的检查工具或独立验收流程。

## 评论回复的独立生命周期（2026-12-03）

完整回复由 `CommentRepliesViewModel` 持有并通过最小 Repository 接口注入；关闭后释放列表及请求上下文。`DetailViewModel` 只维护主评论与预览，避免两份回复分页实现。`CommentItemView` 统一主评论、原评论和回复的展示，`AppSheet` 仅承担原生弹层宿主。实现与验收见 [评论回复记录](COMMENT_REPLIES_VERIFICATION.md)。

## 用户体验补全组织增量（2026-12-03）

草稿最小存储接口及数据在 `model/ComposeDraft.ets`，本机文件所有权在 `service/ComposeDraftStore.ets`，编辑流程在原 ComposeViewModel，返回事件由原共享导航委托给当前编辑器。收藏沿用原 Repository 分工，不在页面增加网络或解析链路。用户搜索与社交列表共用 `views/SocialUserRow.ets`；SearchRepository 接口因门面及多个调用方共享，放在 `service/SearchRepositoryContract.ets` 并由原 ViewModel 兼容导出。私信前台状态由 EntryAbility 写入 `service/AppVisibility.ets`，页面拥有更新定时器并在隐藏/后台停止。行为、受控响应回归与实际验收边界见 [用户体验补全验证](UX_COMPLETION_VERIFICATION.md)。

## 阅读与编辑表情补全（2026-12-11）

阅读和编辑共享公开目录生命周期，平台富文本编辑与图片资源所有权留在公共组件，纯文本位置映射、历史与重试策略留在服务层；验证和原生边界见[表情编辑验证](EMOTION_EDITOR_VERIFICATION.md)。

## 阅读与媒体边界（2026-12-16）

- 离线正文、屏蔽和本机特别关注共用 `ReadingStore`。账号切换沿用 `AuthAccountCoordinator → FeedViewModel`，只在持久层使用账号键。阅读记录默认关闭。启用后保存最近 20 条记录、两条时间线各 10 条离线正文，以及微博位置、作者名、微博字符串 ID、限长正文和一层转发文字，不保留原始响应、图片或互动状态。详情读取通过注入的 ReadingStore 补全已有记录，账号代次和请求上下文共同限制写回。
- `PostFilter` 和 `PostCategoryBar` 复用于个人主页和收藏。评论最新排序与时间线复用 `PostTimelineSorter`，分页沿用服务端游标。主评论、楼中楼和时间线复用 `CursorHistory`，各自决定空页、页码和手动继续的语义。
- `WeiboParser` 保持解析入口并组装时间线。`WeiboUserParser` 负责用户字段，`WeiboPostParser` 负责微博正文、转发与媒体，`WeiboCommentParser` 负责评论和回复，三类评论列表共享条目转换，分别处理各自的游标或页码。`PostBodyText`、`CommentOrderHeader` 分别负责正文和排序控件。`MediaCacheRegistry` 负责临时空间配额和清理，`VideoPictureSession` 只在用户从播放中的内嵌视频主动进入画中画时接管播放。
- `MediaActionService` 保留相册保存、系统分享与原有导出。每次传输由 `MediaTransfer` 持有请求、取消信号和临时文件，纯类型与大小限制由 `MediaActionPolicy` 提供。
- `ShareInbox` 通过可注入的 `SharedRecordReader` 读取系统分享，只暂存一条外部文本或链接，经用户确认追加到编辑器。桌面卡片在 `widget` 中，`ShortcutRequest` 仅接受热搜和阅读管理两个入口，导航仍由 Index 持有。

- 设置开关统一使用 SettingsSwitchRow。PostInteractionStore 的强缓存保持 LRU，弱索引只持有淘汰项。测试入口驱动固定数据列表，采样工具独立于业务代码，见[持续浏览与多设备记录](ENDURANCE_LAYOUT_QA.md)。

## 外壳和播放控件拆分（2026-12-16）

| 宿主 | 子组件 | 边界 |
| --- | --- | --- |
| Index | views/HomeTitleBar | 标题栏组装关注与热门切换、热搜、发布、通知和刷新。Index 继续创建共享导航栈，负责页签重选回顶、标题样式和目的页映射。 |
| AppVideoPlayer | common/components/VideoPlaybackControls | 控件只呈现状态和分发输入，触摸取消、键盘、拖动和方向切换交回宿主。宿主持有播放器、进度恢复、全屏会话及定时器。 |
| WeiboPostCard | views/PostMediaContent | 有媒体时才挂载子组件，局部宽度变化只参与媒体布局。卡片保留预览、直播跳转和写入流程。 |
| DetailPageView | views/DetailCommentComposer | 输入栏持有焦点请求并上报高度，页面持有草稿、发送状态、HDS 背板及回复列表生命周期。 |

原生截图的 controls 场景同时挂载标题栏和两种播放控件。检查器使用同一窗口中的刷新或更多按钮宽度作为进度条最小可操作宽度的回归参照，不依赖模拟密度值。

## 本机分组与离线正文（2026-12-16）

ReadingStore 复用账号级存储，分组和阅读记录独立开关。刷新请求由 FeedViewModel 同时检查时间线请求序号和离线缓存代次。账号变更、开关变化、移除或清空会使旧请求的离线写回失效，清除缓存不会取消用户正在等待的在线刷新。历史、关注及热门共用正文裁剪、转发文本、搜索与移除策略。缓存只保留有限文本，不持久化媒体地址与互动状态。

HomeFeedListView 只对关注流应用当前本地成员集，再应用屏蔽规则。未选择分组时成员集为空引用，选中空分组时成员集为空数组，保留两种不同的结果。分组切换不改变服务端游标。WeiboPostCard 的分组和屏蔽菜单捕获账号代次，跨账号的旧菜单回调失效。SavedReadingPosts 复用设置和首页离线入口的浏览逻辑，在线查看仍沿用共享详情导航。
