# ResponsiveContent 断点列宽修复

## 原因与范围

`WINDOW_BREAKPOINTS = ['600vp', '840vp']` 是两个自定义断点，依次产生 `xs/sm/md` 三档。原容器却使用 `xs/sm/md/lg = 12/12/10/8`，所以 600vp 仍为 12 列，840vp 为 10 列，8 列配置不可达。

现复用原 `GridRow/GridCol`、窗口参照、12 列总数和 16vp 列间距，将 span 调整为 `12/10/8`、offset 调整为 `0/1/2`。同时纠正常量文件的档位注释。窗口阈值、侧栏阈值、安全区、页边距、图标及事件代码均未修改；不增加页面私有宽度实现。

栅格内容宽度按列间距计算，不能直接用窗口宽度乘 10/12 或 8/12：若 GridRow 可用宽为 W、间距为 g，则单列宽为 `(W - 11g) / 12`，span 为 n 时内容宽为 `n × 单列宽 + (n - 1)g`。断点参照窗口，栅格几何计算参照当前宿主可用宽度。

## 调用方检查

共 21 个调用视图，均沿用同一公共容器：

| 页面组 | 调用视图 | 布局检查重点 |
| --- | --- | --- |
| 信息流与搜索 | HomeFeedListView、SearchTabView、EntitySearchPageView、HotSearchPageView、FavoritesPageView、RepostListPageView | 列表占满内容列；卡片页边距仍由原列表或条目负责 |
| 详情与评论 | DetailPageView、CommentRepliesView | 评论半模态与详情容器为兄弟结构，不重复套用收窄 |
| 资料与社交 | ProfileTabView、ProfilePageView、SocialListPageView | 资料、用户行及虚拟列表继续使用内容列尺寸 |
| 消息 | NotificationCenterPageView、DirectMessageListPageView、DirectMessageThreadPageView | 卡片、时间区、输入和工具条受内容列约束 |
| 设置 | SettingsTabView、SettingsAppearanceView、SettingsPrivacyView | 原滚动容器、行布局及页边距保持原有责任 |
| 账号与编辑 | AccountsPageView、LoginPageView、ComposePageView | 原账号列表、WebView和编辑区布局；不改加载、登录与发布流程 |
| 媒体 | VideoPageView | 原播放器比例、播放协调及页边距不变 |

已检查宽屏根侧栏：内容在侧栏剩余宿主内居中，仍按窗口宽度选择档位。代码审查未发现必须单独修改的调用方。

## 验证记录

- 本次普通应用 HAP 构建通过（29.223 秒）。
- UI 检查器自测通过；全量 UI 检查通过（199 个 ArkTS 文件、111 个尺寸资源）。
- 恢复普通源码后的测试 HAP 构建通过（9.253 秒），原生 Hypium 569/569 通过，Failure/Error/Ignore 均为 0，ResultCode 0，测试耗时 8216ms。
- UI 静态检查及自测在临时夹具恢复后再次通过；代码审查未发现可操作问题。
- 提交前以 `994ab97` 加本次精确暂存内容导出独立快照，未带入其他工作区改动：应用构建通过（22.617 秒），UI 自测及全量检查通过（198 个 ArkTS 文件、111 个尺寸资源）。此项验证提交快照的编译与静态规则，不替代上述工作区原生验收；构建日志见证据目录 `commit-snapshot-build.log`。

## 原生视觉与几何验收

环境为原 API26 模拟器（HDC `127.0.0.1:5555`），通过运行时配置调整窗口 vp 与字号。未操作并行任务的其他设备。保留 [58 对原生截图和 UI 树清单](../test_data_20261211_responsive_content/final-synthetic-screenshots.json)。

| 验证 | 覆盖与结果 |
| --- | --- |
| 全宽栅格标尺 | 599/600/839/840vp 分别为 12/10/10/8 列，偏移 0/1/1/2；边界与含间距公式一致 |
| 受限宿主标尺 | 840/1000vp 侧栏剩余区域、600/840vp 原生 AppSheet，共 4 场景，居中及列宽均通过 |
| 全部调用视图 | 21 页分别捕获 600vp 默认字号中文浅色、840vp 默认字号英文深色，共 42 张；所有 GridCol 几何符合对应档位，可见交互控件无水平越界 |
| 字体及宿主代表 | 另 8 张覆盖 320vp/1.75 倍通知、发布及设置，440vp/1.3 倍资料操作，840vp/1.3 倍与 1000vp/1.75 倍侧栏首页卡片，以及 600vp/1.3 倍和 840vp/1.75 倍回复 AppSheet |

精确边界见 [标尺测量](../test_data_20261211_responsive_content/ruler-checks.json)，页面配置、列边界及可见控件检查见 [页面测量](../test_data_20261211_responsive_content/pages-checks.json)。首页与通知使用合成卡片，资料操作、发布编辑区与工具栏、私信输入、设置行均有内容样本。原生验证者目视抽查 11 张代表图，未见本次收窄引起的重叠或越界；其他截图完成几何和控件边界检查，未作全部逐像素验收。构建与测试日志、抽查列表见证据目录的 [验证总结](../test_data_20261211_responsive_content/verification-summary.md)。

## 测试隔离与未验边界

复用生产公共容器及原有图标实现。21 页中 9 页直接使用安全组件，12 页在临时副本中禁用生命周期加载、草稿保存等副作用；登录 WebView 指向 `about:blank`，部分列表采用受控错误状态。具体差异见 [临时副本边界](../test_data_20261211_responsive_content/pages-copy-boundaries.json)。这些截图验证渲染布局，不证明全部列表数据状态或真实登录、网络、发布、私信发送和媒体播放流程。

两份测试宿主和两份脚本夹具均与本轮 fresh 备份逐字节相同，12 个临时页面副本已删除，199 份生产 ETS 哈希无漂移，普通生产入口已恢复前台；见 [恢复检查](../test_data_20261211_responsive_content/restoration-checks.json)。本次未改动业务回调、图标、导航及确认流程。

未进行真机/API23、完整生产导航栈、连续窗口缩放、读屏、所有字体/语言/主题组合、全部列表状态及照片背景矩阵验收。不以构建或受控截图替代真实业务验收。
