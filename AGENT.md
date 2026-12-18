# 微澜 — 工程导航与操作参考

本文件提供实现入口、典型改法和平台使用参考。通用强制规则与专项规范索引统一见 [AGENTS.md](AGENTS.md)，专项细则在其链接的规范中维护；开始实现前先读该文件，再按任务阅读本导航及实际代码。此处的流程示例不代表功能已验收，也不替代当前 SDK 定义与项目配置。

当前能力与验收状态统一见 [docs/CURRENT_STATUS.md](docs/CURRENT_STATUS.md)；产品与技术首版文档已标为历史参考。

## 按任务定位实现

以下是导航入口，按本次任务选读，不要求每次全量读取整个目录。

| 任务 | 入口与用途 |
|------|-----------|
| 外壳与路由 | `entry/src/main/ets/pages/Index.ets`：导航栈、`pageMap`、窄屏页签、宽屏侧栏及沉浸布局；`common/constants/`：页签、路由、偏好 key 等逻辑常量 |
| 草稿与收藏 | `model/ComposeDraft.ets`、`service/ComposeDraftStore.ets`、`viewmodel/ComposeViewModel.ets`：账号草稿及返回保护；`viewmodel/FavoritesViewModel.ets`、`views/FavoritesPageView.ets`：收藏读取、分页与共享互动状态 |
| 搜索与失败反馈 | `service/SearchHistoryStore.ets`、`SearchRepositoryContract.ets`、`SearchPostMatcher.ets`；`views/SocialUserRow.ets` 共用用户行；`service/FailurePresentation.ets` 统一写操作失败展示，结果不明仍由原核实流程处理 |
| 页面与状态 | `entry/src/main/ets/views/`：展示页面；`viewmodel/`：首页、详情、搜索、账号及设置相关状态与流程；`model/`：业务模型与设置选项 |
| 帖子互动同步 | `service/PostInteractionStore.ets`：共享可观察状态、读取版本和校准合并；`viewmodel/PostInteractionViewModel.ets`：点赞/转发写流程；`DetailViewModel`：评论写回。`WeiboRepository.postDetail(id, false)` 校准不展开长文；`postInteractionSnapshot(id)` 用于核实服务端原值。验证见 `docs/POST_INTERACTION_VERIFICATION.md`、`docs/LIKE_REAL_API_DIAGNOSIS.md` |
| 网络与解析 | `service/WeiboHttpClient.ets`、`WeiboRepository.ets`、`WeiboRequestPolicy.ets` 及其他请求策略、`Weibo*Parser.ets`：统一请求、仓库接口与解析 |
| 会话与账号 | `service/AccountManager.ets`、`WeiboSession.ets`、`SecureAccountVault.ets`、`AccountCookiePolicy.ets`、`SessionCookiePolicy.ets` |
| 公共 UI 与列表 | `common/components/`、`common/styles/`、`views/ResponsiveContent.ets`、`service/ListItemKeys.ets`；长列表优先检查 `AppVirtualPagedList.ets` |
| 媒体与缓存 | `common/components/AppVideoPlayer.ets`、`service/InlineVideoCoordinator.ets`、`AnimatedImageService.ets`、`ImageFileCache.ets`、`ImageResources.ets` 及相关图片/富文本缓存；图片策略与验证见 [图片缓存](docs/IMAGE_CACHE.md) |
| 窗口与系统能力 | `entryability/EntryAbility.ets`、`service/DeviceService.ets`、`SafeAreaController.ets`、`FullscreenSystemBarController.ets`、`MaterialController.ets`、`AntiPeep.ets`、`GripSensor.ets` |
| 资源与视觉 | `resources/{base,dark}/element/color.json`、`resources/base/element/float.json`、`resources/{base,zh_CN}/element/string.json`；规则与验收入口见 `AGENTS.md` 的 UI、资源章节 |
| 测试 | `entry/src/ohosTest/ets/test/`；套件注册入口 `List.test.ets`；`scripts/check-ui-spec.mjs` 与 `.github/workflows/ui-spec.yml` 为 UI 规范检查入口 |

上述相对路径未写完整前缀时，均以 `entry/src/main/ets/` 为起点；资源目录以 `entry/src/main/` 为起点。

## 结构与规则索引

- 表情编辑：`common/components/EmotionTextEditor` 管理原生编辑与图片租约，`service/EmotionEditorDocument` 统一纯文本 UTF-16 与图文位置映射，`EmotionEditorStyledText` 管理图片元数据和增量更新；发送/草稿仍用原标记。验证与未验边界见 [表情编辑验证](docs/EMOTION_EDITOR_VERIFICATION.md)。

- 阅读表情：`SocialEmotionCatalog` 复用公开表情目录与安全 URL 策略，`SocialRichTextCache` 拆分普通文本，`SocialRichText` 统一正文/转发/评论内联显示；目录与图片失败保留标记。见 [阅读表情验证](docs/RICH_TEXT_EMOTION_VERIFICATION.md)。

- 发布编辑辅助：`ComposeAssistViewModel` 管理用户/话题搜索与动态表情目录，`ComposeTextEditing` 管理选区插入，附件预览沿用 `ImageViewport`；数据来源、缓存及验证边界见 [编辑页验证](docs/COMPOSE_EDITING_VERIFICATION.md)。

- 评论回复：`CommentItemView` 统一阅读行，`CommentRepliesViewModel` 管理弹层独立分页，`AppSheet` 是根 Stack 内的原生半模态宿主；协议与验证见 [评论回复记录](docs/COMMENT_REPLIES_VERIFICATION.md)。 主评论与楼中楼的 ID/type 游标复用 `CommentFlowCursor`；评论及未登录热门的续页参数、失败提示和实测边界见 [分页验证](docs/PAGINATION_FAILURE_VERIFICATION.md)。

- 代码放置、职责拆分、依赖注入示例及存量治理顺序：见 [代码组织指南](docs/CODE_ORGANIZATION.md)；强制约束见 [AGENTS.md 的代码组织与依赖边界](AGENTS.md#代码组织与依赖边界)。
- 私信、通知、社交列表的最小 Repository 接口与构造器注入见对应 ViewModel；行为测试为四个同名 `*.test.ets`，共用 `TestResultQueue.ets` 控制响应，验证记录见 [列表治理验证](docs/LIST_GOVERNANCE_VERIFICATION.md)。
- 列表去重与合并：`service/ListMerge.ets` 提供保留已有项的 `appendUnique` 和整体首次优先的 `concatUnique`；排序仍由 `PostTimelineSorter` 负责，分页与筛选保留在原调用方。行为与验证见 [公共合并验证](docs/LIST_MERGE_VERIFICATION.md)。
- 播放器职责：`service/VideoPlaybackPolicy.ets` 为纯策略，`VideoFullscreenSession.ets` 管理全屏交接状态，`VideoProgressBinding.ets` 管理进度绑定与恢复等待；组件保留原生控制器及窗口资源所有权。验证见 [播放器治理记录](docs/VIDEO_PLAYER_GOVERNANCE_VERIFICATION.md)、[模拟器交互验收](docs/VIDEO_NATIVE_ACCEPTANCE.md)、[真机真实微博视频验收](docs/VIDEO_REAL_DEVICE_ACCEPTANCE.md)及[互斥与强停补验](docs/VIDEO_MUTEX_RESTART_ACCEPTANCE.md)、[网络异常与重试验收](docs/VIDEO_NETWORK_ACCEPTANCE.md)、[加载与切换竞态验收](docs/VIDEO_LIFECYCLE_RACE_ACCEPTANCE.md)。
- Repository 业务拆分：`WeiboRepository` 为兼容门面，委托会话、微博、评论、用户、通知、私信及发布仓库；`WeiboRepositoryContext` 共享既有传输、互动状态和写保护。方法与验证见 [Repository 治理记录](docs/REPOSITORY_GOVERNANCE_VERIFICATION.md)。
- 账号与外壳：`viewmodel/AuthAccountCoordinator.ets` 组装账号失效传播，`service/shell/NoticePresentation.ets` 管理外壳通知生命周期；`AuthViewModel` 保留账号流程，`Index` 保留共享导航、页面 Builder 和原生适配。见 [账号与外壳治理](docs/AUTH_SHELL_GOVERNANCE_VERIFICATION.md)。
- 目录职责、V2 状态、共享状态、导航模型及窗口订阅所有权：见 `AGENTS.md`“架构、状态与导航”。
- ArkTS 类型、对象、函数、组件及导入限制：见 [ArkTS 语法规范](docs/ARKTS_SPEC.md)；SDK/入口不变量仍见 [AGENTS.md](AGENTS.md#arkts-与工程兼容约束)。
- 常量、国际化和图标源文件管理：见 `AGENTS.md`“资源、国际化与图标”；尺寸、文字角色及视觉验收见 `docs/UI_SPEC.md`。
- 窄屏/宽屏外壳可参考 `Index.ets` 的 `tabShell()` / `wideShell()`；复用当前内容 Builder，不照搬模板中已经不存在的页签。

## 常见改动怎么做

- **加一个设置项**：`common/constants` 加语义 id（如需）→ `model/AppSettings.ets` 加 `@Trace` 字段 → `service/SettingsStore.ets` 读写 key → `viewmodel/SettingsViewModel.ets` 加 setter → `views/SettingsTabView.ets` 加一行。
- **加一个页签**：`common/constants/NavigationConstants.ets` 加 `TabIndex` → `views/` 加页面 → `pages/Index.ets` 同步窄屏 `HdsTabs` 与宽屏侧栏的入口及内容分支。
- **加一个二级页**：`common/constants/RouterConstants.ets` 加路由名 → 新页面用 `HdsNavDestination` 作根节点 → `pages/Index.ets` 的 `pageMap` 加分支 → 用 `navPathStack.pushPath(new NavPathInfo(名字, ''))` 跳转。
  多模块/独立分发时改用**系统路由表**：`router_map.json`（`name` / `pageSourceFile` / `buildFunction`）+ `module.json5` 的 `"routerMap": "$profile:router_map"`，并**删掉** `.navDestination(pageMap)` —— 两套机制互斥。目标页导出同名 `@Builder`，页面里 `onReady((ctx) => this.stack = ctx.pathStack)` 取栈；`aboutToAppear` 里不要做栈操作。
- **加一个页签内二级页**：按 `AGENTS.md` 的共享栈规则，通过 `@Param stack: NavPathStack` 接收外壳栈，用 `pushPathByName(名字, 参数对象)` 跳转；需要“页签常驻”时按该规则先记录导航模型决策。
- **改应用级沉浸光感**：只改 `entry/src/main/module.json5` 的 metadata `ohos.arkui.UIMaterial.state`
  （`default` / `enable` / `disable`，别的值平台会静默忽略；feature 模块里配了也不生效；
  `targetSDKVersion` 必须 ≥ 26.0.0）。
  `enable` 让系统清单内的组件默认带材质（Dialog / Toast / 菜单 / AlphabetIndexer / ChipGroup /
  Select / Toggle / Slider / SegmentButton / Navigation 等），并会盖掉组件自己的
  背景色 / 模糊 / 阴影 / 边框；**Popup / Tips / Button 不在清单内**，ENABLE 下仍需组件级显式设置；
  底部页签只有在悬浮样式生效时才默认开启。所以只有"想关掉某个默认开启的组件"时才需要写代码
  （Material.empty）。
  设置页的两行小字就是它的运行时读数：`MaterialController.materialState()`（三态）与
  `globalLevel()`（设备算力档，只读）。
- **改沉浸材质 / 玻璃质感**：默认**不加 `materialColor`**、玻璃用 `ULTRA_THIN`（最通透）；要品牌色调再在 `service/MaterialController.ets` 里显式加半透明字面量。构造入口由 `MaterialController` 统一维护（如 `glassMaterial()` / `glassInteractiveMaterial()` / `menuOptions()` 等），修改前检查实际方法。
  材质**只能在生效区域**挂载：Navigation/NavDestination 标题栏、底部 TabBar（`BarPosition.End`）、弹窗类组件与接口、Slider/Toggle/Select；
  挂到普通页面内容区不报错也**没有任何效果**。同一组件不要再设 `backgroundColor`（会覆盖材质背景）。
  关闭默认开启的材质必须用 `uiMaterial.Material.empty`；`systemMaterial(undefined)` 只是"恢复默认"，
  在应用级 `enable` 下会把默认材质放回来。
  开了 `colorInvert` 的子树，前景色必须用 `$r('sys.color.font_primary')` 这类特殊系统资源色才会被智能反色。
- **改底部沉浸布局**：窗口保持全屏布局，根背景扩展到系统安全区；首页 `List` 占满页签内容区，
  在窄屏用 `contentEndOffset` 留出悬浮 HdsTabs 与系统导航提示条的末尾滚动距离，宽屏侧栏时为 0。
  设置等滚动页面的末尾补偿放在滚动内容内，并复用安全区与公共偏移计算。固定悬浮操作条还需增加末尾偏移，
  不要在滚动视口外加底部占位。
- **改标题栏/内容关系**：检查 `pages/Index.ets` 的内容穿透、安全区及滚动联动，标题栏/状态栏的滑动显隐由 `TITLE_BAR_DYNAMIC_HIDE`（+ `TITLE_BAR_HIDE_OFFSET_VP` / `TITLE_BAR_HIDE_RATIO`）等配置控制；具体组装位置以当前外壳实现为准。

## 图标：Keyline + 业务标识 + HM Symbol

功能图标入口为 `common/components/AppIcon.ets`，名称见 `common/constants/AppIconName.ets`；`views/AppIcon.ets` 仅兼容转导出。Keyline 共享外部 HAR（`../HAR/keyline-icons`）的固定版本、许可、搜索及再生成方法见 [共享模块说明](../HAR/keyline-icons/README.md)。组件尺寸继续使用 `float.json` 的 vp 资源，颜色使用资源或现有主题色入口。

功能图标按业务用途选择 `AppIconName`（如 `THEME_COLOR`、`CACHE_CAPACITY`），相同图形在 `AppIcon` 内复用渲染分支。纯图标操作使用 `AppIconButton` 并提供字符串资源读屏标签；`GlassIconButton` 保留悬浮玻璃入口并复用该实现。原生图文按钮使用 `AppActionLabel`，由外层 Button 继续维护事件、禁用状态和完整读屏标签；公共图标本身不重复获得读屏焦点。菜单通过现有 `MenuItemSpec.withIcon()` 配置图标，选项及倍速列表继续使用文字和选中反馈。

图标源文件、构建产物与页面入口遵循 `AGENTS.md`“资源、国际化与图标”。本机 SDK 的 Search、HDS 侧栏和 SnackBar 均支持图片来源，本项目已使用对应的 Keyline `*IconSource`；不要将当前曾使用 Symbol 的写法误认为接口只支持 Symbol。以下为确需 Symbol 的接口及系统图形使用参考。

- 平台接口中的独立图标 `SymbolGlyph($r('sys.symbol.*'))`；文本内混排用 `SymbolSpan`，但它**必须放在 `Text` 里**
  （放别处不显示），且不支持通用属性和事件。
- 两个组件都是**内置组件，禁止 import**；只有 `SymbolGlyphModifier` 从 `@kit.ArkUI` 导入。
- 值只能是 `sys.symbol.*`；不要用 `$r('app.media.*')` / `$rawfile()` / 字符串。图标名必须在官方字典里
  （可查询本机 SDK 的 `sysResource.js`；本仓库没有 `check-template.mjs`，不要将不存在的脚本当作已执行的检查）。
- `fontColor` 传数组；`SINGLE`（默认）只吃第一个颜色，多色要 `MULTIPLE_COLOR`。
- 动效：`effectStrategy`（启动即播，不可中途控制）与 `symbolEffect`（布尔控制播放 / 数值触发一次）
  **二选一**，同一个图标不要混用。
- 运行时改样式用 `SymbolGlyphModifier` + `.attributeModifier()`：本 SDK 的构造器只接受可选 src，
  **不要**照抄文档的 `new SymbolGlyphModifier({ fontSize, fontColor })`；先建实例再赋值属性。

## 构建 / 运行

先确认本机工具、SDK、当前签名与目标设备，以下为命令入口，不代表已执行或通过。

```bash
# 使用本机已配置的 DevEco CLI
devecocli build
devecocli run

# 或使用本机可用的 Hvigor wrapper 构建 entry HAP（与 README 一致）
hvigorw --mode module -p module=entry@default -p product=default assembleHap
```

构建以实际日志中的 `BUILD SUCCESSFUL` 为依据；测试按本机 DevEco/Hypium 配置运行 `ohosTest`，以测试报告确认套件实际执行，不能用 HAP 构建结果替代测试结果。

完整原生回归前，确认 HDC 目标确属本次设备并已解锁；唤醒屏幕不能替代解锁。`TestAbility` 等内容加载与窗口 `SHOWN` 后才运行，用独立窗口保活租约支持长用例；锁屏/窗口启动失败仍报失败，不自动解锁或绕过销毁检查。命令、完整报告判定与复验记录见 [完整原生回归](docs/NATIVE_REGRESSION_VERIFICATION.md)。

真机安装需要有效签名，在 DevEco Studio 配置自己的调试签名，或使用本机支持的 `devecocli auth login` / `devecocli signature generate` 流程。仓库根 `build-profile.json5` 不保存机器签名。签名放在 Git 忽略的 `build-profile.local.json`（权限 600），使用 `signingConfigs` 数组和 `productSigning` 对象（产品名 → 签名配置名）；根 `hvigorfile.ts` 在节点求值后、模块初始化前只向内存配置注入，不回写跟踪文件。缺少本地文件时构建未签名包；文件格式或产品映射无效时停止构建，错误信息不输出配置值。不要输出本地密码或将该文件带入提交。使用防窥权限 `ohos.permission.DLP_GET_HIDE_STATUS` 时，证书的 `allowed-acls` 需包含该权限；安装失败时检查权限与签名是否匹配。

产品 SDK 配置位于根 `build-profile.json5`，模块 Stage 配置位于 `entry/build-profile.json5`；兼容与升级规则见 `AGENTS.md`。

## 平台限制（别硬刚）

- 沉浸光感（`hdsMaterial`）/ 点光源（`hdsEffect`）仅**手机、平板**；点光源不要放进滚动容器。
- **组件级沉浸光感**（通用属性 `systemMaterial`、菜单/弹窗 options 里的 `systemMaterial`、`lightEffect`）需要 `targetSdkVersion >= 26` 且 `uiMaterial.isImmersiveMaterialSupported()` 为真；目标 SDK 的维护遵循 `AGENTS.md`，低版本/不支持时 `MaterialController` 统一返回 `undefined` 降级（不报错、不崩），标题栏/页面的 HDS `systemMaterialEffect` 不受影响。
- **材质等级只能查不能设**（`uiMaterial`）：`EXQUISITE` / `GENTLE` / `SMOOTH` 三档由设备算力决定，没有 `ADAPTIVE`、也没有 setter；
  `hdsMaterial` 可以设四档，但必须用 `ADAPTIVE`（低算力设备上强设高等级会卡顿发热），本工程 `params()` 已在 `SMOOTH` 设备上强制收敛。
- **通透玻璃**的性能与视觉边界：`systemMaterial` 只装饰当前组件（不继承），功耗上只保留少量小面积玻璃、不要在系统材质上再叠加一层；玻璃后面不要长期放视频/动图等持续变化的内容。设备算力等级不同、系统"光感强度"不同，效果本来就不同，不要试图强行统一。
- **模拟器**可检查布局、能力守卫和自身材质渲染，支持程度以当前实例的运行探测为准；不能将模拟器结果作为真机光感、智感握姿或防窥保护的证明，设备体验仍须真机验收。

## 编辑辅助面板分页与材质

话题和用户选择共用 `ComposeAssistPanel`，续页由 `AppVirtualPagedList` 预取回调进入 `ComposeAssistViewModel.loadMore()`；失败保留内容并显式重试。`AppSheet` 的通透材质是可选项，由 `MaterialController` 统一构造，子搜索与选择行只继承样式。验证与设备边界见[选择面板验证](docs/COMPOSE_ASSIST_PANEL_VERIFICATION.md)。

- 解析与传输入口见 [代码组织指南](docs/CODE_ORGANIZATION.md)。业务调用继续使用 WeiboParser 和 MediaActionService，评论、微博内容和传输实现分别在 WeiboCommentParser、WeiboPostParser 和 MediaTransfer。
- 收藏读取：`WeiboParser.parseFavorites` 将明确删除标记转为不可操作占位，保留列表顺序与分页；异常条目不写共享互动状态。根因及真实只读验收见[收藏加载验证](docs/FAVORITES_LOADING_VERIFICATION.md)。

### 阅读优化与原生回归（2026-12-16）

- 阅读行为和边界见 [代码组织指南](docs/CODE_ORGANIZATION.md#阅读与媒体边界2026-12-16) 和 [优化验收记录](docs/OPTIMIZATION_QA.md)。
- Node 24 运行 `node scripts/check-integrity.mjs` 及 `node --test scripts/tests/*.test.mjs`。原生构建入口为 `scripts/check-native.sh`，传入已核对、已解锁的专用模拟器 ID 后会覆盖安装主包和测试包并检查完整报告。原生截图夹具在构建时会临时替换测试入口，不可同时构建或运行原生测试。

- 原生窗口、折叠切换及固定数据持续滚动复跑见[持续浏览与多设备验收](docs/ENDURANCE_LAYOUT_QA.md#复跑)。仅测试入口接收 endurance 场景。

### 外壳与业务子组件

- 标题按钮和关注/热门入口在 `views/HomeTitleBar.ets`，标题配置和共享导航栈在 `pages/Index.ets`。
- 播放控制条见 `common/components/VideoPlaybackControls.ets`，微博媒体布局见 `views/PostMediaContent.ets`，详情输入栏见 `views/DetailCommentComposer.ets`。状态归属见[组织指南](docs/CODE_ORGANIZATION.md#外壳和播放控件拆分2026-12-16)。
- 仅检查以上场景时，沿用原生截图脚本并传入 `--screens controls,feed,detail,media,video --matrix`。

### 本机关注分组与离线阅读

- 账号数据、成员上限和缓存失效见 `service/ReadingStore.ets` 与 `common/constants/UserContentLimits.ets`。作者菜单在 `views/WeiboPostCard.ets`，分组过滤在 `views/HomeFeedListView.ets`，分组管理在 `views/ReadingSection.ets`。
- 首页读取失败时从共享导航栈进入 `PAGE_OFFLINE`。独立阅读页与设置内嵌列表都用 `views/SavedReadingPosts.ets`。原生夹具新增 `--screens groups,group-feed,offline,feed-offline,reading --matrix`，分组场景只验受控展示，不能代替登录验收。
