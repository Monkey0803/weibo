# 微澜当前实现与验收索引

2026-12-18 补记（其余条目沿用 12 月 2 日核对结果）。参见[产品审查计划](PRODUCT_UI_AUDIT_2026-12-18.md)和[分阶段验收记录](UI_ACCEPTANCE.md)。

- P0 移除本机账号、批量清空阅读数据和关闭有记录的阅读保存前确认后果。
- P1 统一列表失败提示和恢复入口，合并主页重复错误，精简游客浏览、搜索与缓存管理。区分草稿恢复、附件缺失和保存失败。
- P2 卡片光晕默认关闭，保留已有偏好。阅读规则和分组按需展开。离线移除提示影响范围。分享内容经确认后追加到草稿。

## 文档分工

- [AGENTS.md](../AGENTS.md)：通用强制约束、专项规范索引、开发流程及交付要求。
- [ARKTS_SPEC.md](ARKTS_SPEC.md)：ArkTS 语法与组件细则。
- [AGENT.md](../AGENT.md)：实现导航、操作入口、平台参考。
- 本页：当前能力、实际工程结构和验收索引，集中维护当前状态。
- [PRD.md](PRD.md)、[TECH_DESIGN.md](TECH_DESIGN.md)：2026-11-25 历史首版规划；保留原始范围和候选设计，不作为当前功能限制或已验收证明。
- [UI_SPEC.md](UI_SPEC.md)：视觉规则；[UI_ACCEPTANCE.md](UI_ACCEPTANCE.md)：按版本与环境分开的原生验收记录。

## 当前能力与验证边界

| 能力 | 当前实现入口 | 验证入口与剩余边界 |
| --- | --- | --- |
| 官方网页登录、会话探测、账号切换/退出 | [LoginPageView](../entry/src/main/ets/views/LoginPageView.ets)、[AuthViewModel](../entry/src/main/ets/viewmodel/AuthViewModel.ets)、[AccountManager](../entry/src/main/ets/service/AccountManager.ets) | [P1 记录](P1_FIX_VERIFICATION.md)：会话代次、串行转换及失败保护有回归；不表示所有网页登录方式、账号权限与风控均已真机通过。 |
| 关注/热门时间线、热搜、分类搜索 | [WeiboRepository](../entry/src/main/ets/service/WeiboRepository.ets)、[WeiboRequestPolicy](../entry/src/main/ets/service/WeiboRequestPolicy.ets)、[FeedViewModel](../entry/src/main/ets/viewmodel/FeedViewModel.ets) | [2026-11-30 接口记录](P0_P2_IMPLEMENTATION.md)包含部分真实读取验收；历史成功不保证当前网络/账号环境仍可用。 [游客热门记录](GUEST_HOT_FEED_VERIFICATION.md)修正拒绝响应空列表误报，新增官方网页会话初始化入口；现有未登录会话的原生公开读取及仍被拒绝的范围见[全接口审计](API_FAILURE_AUDIT.md)；全新无Cookie环境已验证：首次直读HTTP432，经官方游客网页初始化后未登录原生热门成功读取15条；正式包复核及边界见[游客热门记录](GUEST_HOT_FEED_VERIFICATION.md)。 |
| 微博详情、评论分页及楼中楼、用户资料与微博、关注/粉丝列表 | [WeiboParser](../entry/src/main/ets/service/WeiboParser.ets)、[DetailViewModel](../entry/src/main/ets/viewmodel/DetailViewModel.ets)、[ProfileViewModel](../entry/src/main/ets/viewmodel/ProfileViewModel.ets) | [P2 记录](P2_FIX_VERIFICATION.md)覆盖字符串 ID、深度、缺失字段、分页及异步写回；真实接口字段变化仍需单独联调。 |
| 评论、点赞、关注、收藏、转发、删除 | [WeiboRepository](../entry/src/main/ets/service/WeiboRepository.ets)、[PostInteractionViewModel](../entry/src/main/ets/viewmodel/PostInteractionViewModel.ets) | [互动同步记录](POST_INTERACTION_VERIFICATION.md)覆盖共享计数、成功后校准和请求方向回归；[真实接口排查](LIKE_REAL_API_DIAGNOSIS.md)已确认服务端拒绝及客户端旧回读覆盖；客户端修复已加入，当前账号的服务端限流仍未解除，完整真实闭环未通过。[P1](P1_FIX_VERIFICATION.md)/[P2](P2_FIX_VERIFICATION.md)覆盖并发、会话及结果待核实；2026-11-30 的部分关注/收藏写操作记录是历史证据，不能扩展为所有真实写操作都已验收。 |
| 纯文字、纯图片及最多九图发布 | [ComposeViewModel](../entry/src/main/ets/viewmodel/ComposeViewModel.ets)、[ComposePageView](../entry/src/main/ets/views/ComposePageView.ets) | [发布布局记录](COMPOSE_LAYOUT_VERIFICATION.md)覆盖原生九图/大字体/键盘/滚动，使用合成数据；真实相册、真机及真实发布/删除闭环未由该记录证明。视频发布没有实现路径，不列为当前能力。 |
| 通知列表、未读数与目标微博导航 | [NotificationCenterViewModel](../entry/src/main/ets/viewmodel/NotificationCenterViewModel.ets)、[NotificationPostViewModel](../entry/src/main/ets/viewmodel/NotificationPostViewModel.ets) | 已有分类、解析与过期导航保护；[P2](P2_FIX_VERIFICATION.md)不代替完整真实通知链路验收。 |
| 私信会话、历史分页、发送入口 | [DirectMessageThreadViewModel](../entry/src/main/ets/viewmodel/DirectMessageThreadViewModel.ets)、[DirectMessageThreadPageView](../entry/src/main/ets/views/DirectMessageThreadPageView.ets) | [P2](P2_FIX_VERIFICATION.md)含合成长列表虚拟化检查；[布局记录](COMPOSE_LAYOUT_VERIFICATION.md)含输入区检查，真实收发及历史插入滚动锚点未由这些记录证明。 |
| 图片预览、动图、媒体保存 | [PreviewImageCache](../entry/src/main/ets/service/PreviewImageCache.ets)、[AnimatedImageService](../entry/src/main/ets/service/AnimatedImageService.ets)、[MediaActionService](../entry/src/main/ets/service/MediaActionService.ets) | 共用 HTTPS 与逐跳凭据策略；[P2](P2_FIX_VERIFICATION.md)使用可控传输回归，不证明真实 CDN、相册保存或所有格式均可用。媒体保存不等同于完整离线内容库。 |
| 视频播放、单实例协调、跨入口进度与本地恢复 | [AppVideoPlayer](../entry/src/main/ets/common/components/AppVideoPlayer.ets)、[VIDEO_PROGRESS.md](VIDEO_PROGRESS.md) | 以 [UI_ACCEPTANCE.md](UI_ACCEPTANCE.md)中的分版本真机/模拟器记录为准。当前封装 ArkUI Video/VideoController，历史 AVPlayer 规划不代表实际实现。 |
| 深浅色、大字体、响应式和平台材质适配 | [UI_SPEC.md](UI_SPEC.md)、[MaterialController](../entry/src/main/ets/service/MaterialController.ets) | 静态检查、模拟器与真机证据分别看 [UI_ACCEPTANCE.md](UI_ACCEPTANCE.md)；模拟器不能证明设备专属材质、防窥或握姿能力。 |

## 当前工程和数据边界

- 工程使用 entry Stage 模块、ArkTS/ArkUI V2 和 MVVM，实际目录为 `pages/views/viewmodel/service/model/common`，并非历史方案中尚未落地的多 Repository 分包。[WeiboRepository](../entry/src/main/ets/service/WeiboRepository.ets)集中业务接口，[WeiboHttpClient](../entry/src/main/ets/service/WeiboHttpClient.ets)集中传输、错误分类和冷却策略。
- 当前目标 SDK 为 26.0.0，最低兼容为 6.1.0(23)，真值见根 [build-profile.json5](../build-profile.json5)。本机签名由被忽略的本地配置注入，不在本文复制路径、密钥或密码；入口见 [AGENT.md](../AGENT.md#构建--运行)。
- 登录使用官方网页，应用不采集密码/验证码；当前 ArkWeb 会话由 [WeiboSession](../entry/src/main/ets/service/WeiboSession.ets)管理。多账号 Cookie 快照由 [SecureAccountVault](../entry/src/main/ets/service/SecureAccountVault.ets)通过 HUKS 密钥与 AES-GCM 加密后存入 Preferences；这与“原始 Cookie 不进入普通明文 Preferences”的规则一致，也已经超出历史首版的纯内存方案。
- ID 在 JSON 数字转换前由 [WeiboJson](../entry/src/main/ets/service/WeiboJson.ets)保留为字符串。详情关键字段校验、嵌套限制、限流类型和写操作待核实流程已存在；不对可能产生重复副作用的写操作自动重试。传输细节以实际策略和对应测试为准，历史候选接口表不再当作当前端点清单。
- [MediaUrlPolicy](../entry/src/main/ets/service/MediaUrlPolicy.ets)与 [SecureMediaTransport](../entry/src/main/ets/service/SecureMediaTransport.ets)约束 HTTPS 和逐跳凭据；缓存采用各自容量与清理策略。视频进度存在本地持久化，不能再用“没有持久化内容”笼统描述整个应用。

## 验证记录怎么读

[P0_P2_IMPLEMENTATION.md](P0_P2_IMPLEMENTATION.md)的 P0/P1/P2 是当时的功能实施优先级，与本轮 AGENTS 合规问题的 P1/P2/P3 分级不同。[P1_FIX_VERIFICATION.md](P1_FIX_VERIFICATION.md)、[P2_FIX_VERIFICATION.md](P2_FIX_VERIFICATION.md)、[COMPOSE_LAYOUT_VERIFICATION.md](COMPOSE_LAYOUT_VERIFICATION.md)记录不同修复快照，不能互相代替。

本页不维护一个会随每次测试变化的“全项目全部验收通过”标签。当前设备是否连接、接口是否可用，应在需要运行或联调时重新确认，不能把历史“未连接”或“已成功”当成当前环境。P3 的代码及文档验证见 [P3_FIX_VERIFICATION.md](P3_FIX_VERIFICATION.md)。


复查发现的五项 P2 已补充退出回执清理、搜索账号失效、核实完成与状态同步、动图取消/有界队列、通知筛选导航失效；同类 Picker 迟到附件也增加清理。最新源码/原生测试/视觉及未验边界见 [P2_FOLLOWUP_FIX_VERIFICATION.md](P2_FOLLOWUP_FIX_VERIFICATION.md)。

列表代码组织治理第一项已补齐私信、通知与社交列表的依赖注入和受控响应测试；隔离候选构建、原生回归及完整工作区首次构建阻塞分开记录，见 [列表治理验证](LIST_GOVERNANCE_VERIFICATION.md)。

列表代码组织治理第二项已提取公共去重/合并策略，保留各列表的排序、游标、筛选与插入方向；隔离候选构建及原生回归见 [公共合并验证](LIST_MERGE_VERIFICATION.md)。

播放器代码组织治理第三项已分离纯策略、全屏会话状态和进度绑定/恢复等待，组件保留原生控制器与窗口资源所有权；历史构建与回归轮次见 [播放器治理验证](VIDEO_PLAYER_GOVERNANCE_VERIFICATION.md)，测试入口修复后完整默认原生回归两轮 454/454 见 [完整回归记录](NATIVE_REGRESSION_VERIFICATION.md)。`2d25388` 基线已补验 API 26 模拟器实际 HTTPS 播放、行内/全屏及旋转、进度恢复和离开清理，见 [原生交互验收](VIDEO_NATIVE_ACCEPTANCE.md)；后续 `3a144ab` 基线已补验 PLR-AL00/API26 的真实微博 CDN、实际重力旋转、播放交接、页面/后台恢复与离开清理，见 [真机验收](VIDEO_REAL_DEVICE_ACCEPTANCE.md)；独立 `onSeeked` 回调、其他设备/网络及全视觉矩阵未由这些记录证明。

## 图片缓存增量（2026-12-02，工作区）

已接入多档图片元数据、本地文件缓存、图片加载策略与容量设置、二次确认清理、租约保护，以及缩放/长图区域解码。实现和实际验证边界见[图片加载与本地缓存](IMAGE_CACHE.md)，不以本条更新证明真实CDN、真机或相册分享已验收。

### 图片真机续验完成（2026-12-02）

PLR-AL00/API26真实公开帖子已通过九图/点第9张/往返切图、放大平移与复位切图、两条GIF持续播放及退出重进/后台恢复。修复GIF预算取整与被覆盖列表资源占用，补齐原生清理完成屏障；图片专项真机Hypium25/25通过。证据与边界见[真机报告](../test_data_20261202_image_cache_realdevice/reports/README.md)。未执行业务写操作、未清理账号或修改设置；不将此结果扩大为弱网、全主题字体矩阵或FPS性能验收。

测试入口锁屏显示失败与过早启动问题已定位并修复；基于 `e01a356` 的隔离提交候选完整默认原生回归连续两次 454/454 通过（含新增 12 项生命周期测试）。此前完整入口未验项及真实功能边界的区别见 [完整原生回归记录](NATIVE_REGRESSION_VERIFICATION.md)。

### 视频互斥与强停补验（2026-12-03）

PLR-AL00/API26 已用真实微博视频完成同时可见的双向播放互斥、暂停落盘后的强停恢复、播放中直接强停后的定期保存恢复。未发现需修改生产代码的缺陷；真实双账号隔离因没有第二账号仍未执行，取消添加后原账号与进度已恢复。结果和剩余边界见[补验记录](VIDEO_MUTEX_RESTART_ACCEPTANCE.md)。

### 视频网络异常与重试（2026-12-03）

全屏进入阶段的加载错误接收、独立失败状态及重试准备顺序已修正；本轮真机弱网、实际断网和重试结果，以及默认原生回归与尚未覆盖范围，统一见[网络异常验收](VIDEO_NETWORK_ACCEPTANCE.md)。

### 视频生命周期竞态补验（2026-12-03）

已修复全屏退出开始后仍接受回调的校验缺口，新增两项已注册套件用例；首轮真机默认回归 459/459，迁移到最新 main 后完整回归 483/483。真实视频的加载中离开、重试切到另一详情视频及快速全屏结果、进度和资源口径见[补验记录](VIDEO_LIFECYCLE_RACE_ACCEPTANCE.md)。

### 用户体验补全（2026-12-03，工作区）

新增按账号持久化的文字/图片草稿与离开确认、“我的收藏”读取分页、“我的”私信直达及会话前台有界刷新、写操作分类失败提示、按账号搜索历史/热搜入口/用户搜索。实现、构建、原生回归与合成视觉结果分别见[用户体验补全验证](UX_COMPLETION_VERIFICATION.md)；这些工作区能力不表示真实收藏、用户搜索、私信或发布接口已经验收。

## 2026-12-16 时间线与附件回归

- 账号 ID 变化时，FeedViewModel 使两条时间线的旧请求和游标失效。热门流以新对象保留公共展示字段和转发内容，清除账号互动及双向关注标记。当前热门页重新读取首页，非当前页下次选择时读取。保留原滚动偏移，但重新排序后不保证原帖位置。
- 热门分页遇到无新增 ID、非空游标原地停滞或结束游标停止。无游标的页码分页仍可继续。沿用 ListMerge 和原关注流排序。
- 发布选图按选择顺序异步打开、复制和关闭文件，单项失败清理目标文件。未测量真机帧率或复制耗时。
- Node 24 下执行 `node scripts/check-integrity.mjs`，校验 base/zh_CN 字符串键与常用占位符、ArkTS 字面量字符串资源引用及相对静态导入环。在 UI Spec 工作流中同步执行。
- 当前工作区主包、测试包构建通过。Codex_Compose_QA 模拟器首次测试窗口未显示，唤醒并上滑后重跑完整 Hypium，623/623 通过。UI 检查及自测通过，完整性检查覆盖 206 个模块、437 个字符串。宿主机无 Cookie 热门首页请求 HTTP 432，未验证登录态和官方客户端对照。

## 2026-12-16 后续回归

本轮最终模拟器 Hypium 635/635，游客经官方网页返回后可加载原生热门、评论和楼中楼。新增阅读管理、本地分类与搜索、媒体生命周期和原生回归入口。具体能力范围与未验项目见[优化验收](OPTIMIZATION_QA.md)。

## 2026-12-16 离线阅读和本地自动化复验

主包和测试包清理后构建成功，专用手机模拟器 Hypium 645/645，Node 15/15，73 个测试文件注册检查通过。新增阅读位置持久化、正文补全、本地搜索与删除。受控测试覆盖分享迟到响应、画中画会话停止与重启、快捷入口白名单。模拟器实际检查阅读管理和热搜的冷、热启动路由。详细边界见[优化验收](OPTIMIZATION_QA.md)。

## 2026-12-16 持续浏览与响应式复验

新增开关语义组件和测试入口，优化微博互动状态缓存命中与淘汰。改动后平板模拟器 Hypium 647/647，Node 19/19。首次固定数据运行超过半小时；游客触摸浏览、后续复测有阻塞或模拟器重置，不能宣称稳定性达标。详见[持续浏览、多设备和无障碍记录](ENDURANCE_LAYOUT_QA.md)。

## 2026-12-16 本机分组和离线阅读

- 在设置的阅读管理里创建分组，使用微博卡片的更多菜单加入或移出作者，再从关注流顶部选择分组。分组只影响本机显示，不会关注、取消关注或修改微博服务端分组。每个账号最多 5 个自定义组，每组 50 人。特别关注保持独立。
- 卡片菜单支持屏蔽作者或来源。阅读管理可查看和删除规则。收藏搜索也匹配已加载转发的作者和正文，仍支持按图片或视频过滤。
- 可选的阅读保存同时覆盖关注与热门。首页读取失败时，有本机记录才展示入口。离线页与设置共用搜索、展开、移除和在线详情跳转。内容只包含已加载文字及一层转发，不提供媒体下载或完整离线评论。
- 有关受控测试、真实接口边界及内存复验分别见[优化验收](OPTIMIZATION_QA.md)、[持续浏览复验](ENDURANCE_LAYOUT_QA.md)。
