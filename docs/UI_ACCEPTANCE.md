# 微澜视觉尺寸迁移验收

验收日期：2026-12-01。尺寸规范见 [UI_SPEC.md](UI_SPEC.md)。本次不暂存、不提交，保留迁移开始时工作区已有改动。

## 证据与方法

- 截图来自 HarmonyOS 模拟器 `127.0.0.1:5555` 的原生 ArkUI 渲染及 `snapshot_display`；每张截图配套原生布局树。
- `capture-ui-spec.mjs` 临时替换测试入口，复用实际页面和公共组件；构建后立即恢复测试源码。测试数据不进入正式包，不执行发布、私信发送、关注或设置持久化操作。
- 基础场景使用 440vp 窗口；原始画布为 1320×2232px。宽度变化通过窗口自定义密度进行，未更改业务响应式断点。
- 320vp 案例受 SDK 密度上限 4 限制：窗口为 330vp，测试内容容器约束为 320vp。它验证 320vp 内容排版，但不等同于独立 320vp 设备的全部窗口行为。
- 迁移前基线取自任务开始时的源文件快照，隔离构建于 `/tmp/weibo-ui-before-project`；包含此前私信卡片修改，不以 Git HEAD 代替当前工作区基线。
- 文件名包含页面、宽度、字号倍率、浅深色、语言、主题色和背景；`manifest.json` 记录场景及错误/空状态提示。测试夹具的 `UI SPEC` 行仅用于验证当前截图与场景匹配，不属于产品界面。

## 全量页面清单

以下每个基础场景均保存迁移前、迁移后截图。表中的“读取状态”表示实际页面加载后的只读状态；不把空白、网络错误截图当作成功数据列表验收。

| 场景 | 页面或组件 | 数据与核对范围 |
|---|---|---|
| feed | HomeTabView、HomeFeedListView、WeiboPostCard | 本地长正文、中英文、来源、统计，卡片与页边距 |
| search | SearchTabView | 本地搜索结果、搜索输入、卡片 |
| hot | HotSearchPageView | 热搜页读取状态、导航与状态文字 |
| entity | EntitySearchPageView | 实体搜索读取状态、空/错误排版 |
| profile | ProfileContent、ProfileMenuButton | 本地长简介、认证、统计、跨行资料入口 |
| profile-page | ProfilePageView | 他人资料读取状态与容器 |
| mine | ProfileTabView | 我的页面读取状态、资料滚动容器 |
| detail | DetailPageView | 本地长正文、评论区读取状态、回复输入 |
| reposts | RepostListPageView | 转发页读取状态、列表/状态容器 |
| social | SocialListPageView | 社交列表读取状态、页面/错误排版 |
| dm | DirectMessageListPageView | 长姓名、长摘要、跨年日期、空摘要、六种未读数 |
| thread | DirectMessageThreadPageView | 会话读取状态、输入及发送区域 |
| notifications | NotificationCenterPageView | 本地通知、原文摘要、来源时间 |
| compose | ComposePageView | 多行输入、提示、发布操作区域 |
| accounts | AccountsPageView | 当前账号读取状态、登录入口 |
| login | LoginPageView | 登录说明及操作尺寸，不执行登录写操作 |
| settings | SettingsTabView、SettingsOptionRow | 真实设置值、设置名称与尾部选项布局 |
| appearance | SettingsAppearanceView | 外观分组、预览与原生弹窗入口 |
| privacy | SettingsPrivacyView | 说明、隐私设置行 |
| image | ImagePreviewView | 本地图片、图片预览工具条及安全区 |
| image-tab | ImageTabView | 现有功能开关关闭时的占位，不声称验证了启用后的图片业务 |
| video | VideoPageView、AppVideoPlayer | 本地封面和空播放地址的回退/操作区；未作真实流播放验收 |
| media | WeiboMediaGrid、WeiboMediaTile、WeiboLiveCard、AnimatedNetworkImage | 本地媒体、直播结束状态与观看入口 |
| veil | PrivacyVeil | 现有防窥遮罩 |
| components | AppSearch、AppConfirmDialog、AppNoticeBar、AppMenu | 长中英文说明、设置行、弹窗和反馈布局 |
| empty | AppVirtualPagedList、私信空状态 | 空状态文字、边距 |
| error | 私信错误状态与重试按钮 | 长中英文错误、最小点击尺寸 |

`ResponsiveContent` 在列表及宽屏场景中覆盖，`AppIcon`、`GlassIconButton`、`SocialRichText`、`MediaActionOverlay` 在上述页面中覆盖。33 个现有 views 文件均纳入本表或嵌入组件清单。

## 适配矩阵

基础场景 27 个；附加矩阵 40 个，共 67 个配置：

- feed/profile/dm/settings/components/compose：320vp 内容宽度，1.3 / 1.75 倍字号；440vp、1.75 倍、深色。
- feed/settings/dm：599 / 600 / 839 / 840 / 1024vp，检查断点前后与宽屏居中。
- settings/components/compose/profile：320vp、1.75 倍、英文。
- feed/dm/profile：440vp、蓝色主题、保留当前照片背景。

这是一组代表性组合，不表示全部页面在每种宽度、语言和主题下的笛卡尔积测试。首屏之外的内容可滚动，不要求大字号时保持默认字号的首屏信息量。

## 专项核对

| 项目 | 验证方式与结论 |
|---|---|
| 1 / 9 / 10 / 99 / 99+ / 0 | 同屏原生私信夹具；单数字20×20vp，无左右内边距，多数字自适应胶囊，零值隐藏 |
| 角标缩放与读屏 | 数字缩放固定1，完整数量通过 accessibilityText 提供；常规/1.75倍截图与源码核对 |
| 长姓名、摘要、跨年日期、空摘要 | 私信六行样本；姓名/摘要单行省略，日期独立右侧区域 |
| 富文本 | 中英文、链接、话题、提及、换行正文；字号/行高成对迁移 |
| 长设置文案 | 最多两行、弹性主区域、尾部最多40%；设置行最小高度随文字增高 |
| 内容与列表卡 | 页外16vp只有一层；内容16vp内边距/16vp圆角，列表12vp内边距/12vp圆角 |
| 图标和头像 | 图标vp，字体fp；头像用途32/40/48/80vp分档，图标操作区域最小44vp |
| 资料统计 | 默认52vp最小槽位，1.3/1.75倍增加预算；紧凑数字、单行、完整读屏数量 |
| 弹窗 | 说明区可滚动，标题与操作保留空间；未知窗口高度合法回退 |
| 直播回退 | 封面加载失败时不再叠加第二套中心文字，状态标签位置独立 |

## 验证边界

- 刷新、分页、路由、输入及媒体事件绑定保留，相关业务测试与视觉截图分别记录。没有通过发布微博、发送私信或修改账号来验证尺寸。
- 远程读取状态受接口和当前会话影响：他人资料、社交列表、转发、评论及会话并未全部获得真实成功数据；这些页面的成功数据长列表仍需联网验收。
- 视频截图验证封面及失败回退，真实流播放、系统文件选择器、账号登录流程及物理设备上的键盘/折叠切换不在本轮已完成的截图证明范围内。
- 本地头像和媒体夹具采用有效 SVG 资源；不修改项目已有 `startIcon.png` 文件。

## 可重复执行

```bash
node scripts/check-ui-spec.mjs --self-test
node scripts/check-ui-spec.mjs
node scripts/capture-ui-spec.mjs --phase after --output /tmp/weibo-ui-evidence/after --matrix
# 单页补拍也支持矩阵筛选
node scripts/capture-ui-spec.mjs --screens profile --matrix --output /tmp/weibo-ui-evidence/profile
```

运行截图工具会临时安装本应用的主包和测试包；测试入口源码在构建完成或失败时恢复。完成视觉验收后应重新构建并安装正常主包/测试包，避免模拟器留在夹具入口。

## 最终验证记录

- 主应用 `entry@default`、正常测试包 `entry@ohosTest`：构建通过。
- 模拟器现有测试及新增布局回归测试：**180 项通过，0 失败、0 错误**。
- 新增测试覆盖显式 vp 资源的像素换算、统计栏默认/1.3/1.75 字号预算，以及未知弹窗高度的无约束回退。测试包资源编号与主包不同，资源换算测试按名称读取，避免跨包编号误用。
- 静态规范检查：129 个 ArkTS 文件、110 个尺寸资源通过；检查器自测和 `git diff --check` 通过。
- ArkTS/组件代码复审、JavaScript 工具复审均通过；没有尚待修复的审查问题。
- 证据：27 个迁移前、67 个迁移后场景；另补正式资料页 1/1.3/1.75 倍字号，以及英文确认弹窗、深色菜单和长文输入，共 6 个原生截图。
- 正式资料页截图验证了 HDS 标题统计栏、照片背景、实际信息流内容及底部导航；菜单和弹窗通过真实入口打开，长输入实际填入 TextArea，未点击发布。

本机证据目录：`/Users/huxiaohui/.codex/visualizations/2026/12/01/01a23068-88dc-76d0-a3f4-99e52ec732da/ui-spec/`。其中 `INDEX.md` 提供逐页前后对比、67 个配置和交互截图链接；`main-build.log`、`test-build.log`、`tests.log` 分别保存构建与测试记录。前述“验证边界”中的联网与真实流播放项目仍待补验，不计入通过项。

## 提交内容隔离验证（2026-12-01）

为保留既有材质暂存、缓存与业务修改，提交候选使用独立暂存区导出并重新验证：主包、测试包构建通过，167 项测试全部通过，静态检查覆盖125个ArkTS文件、110项尺寸资源。上文180项测试及100张截图属于当时完整工作区的验证记录，不替代隔离提交快照的结果。既有未提交功能重构不包含在本次UI提交中。
