# 微澜优化与验收 · 2026-12-16

## 交付范围

- 账号切换使时间线旧请求失效，重建保留的热门内容并去除互动状态。时间线、评论与楼中楼记录已见游标。发布上传异常保留输入，显示上传进度。私信按已加载的入站消息定位未读。
- 首页提供加载占位、重复点击回顶、刷新后按仍在列表中的微博 ID 定位。关注流保留旧首条时可计算新增数量。评论最新排序仅覆盖已加载评论。搜索联想来自本地历史，收藏检索和图文分类针对已加载的数据。
- 阅读管理按账号区分游客和登录用户。可选大字，最多 20 条屏蔽规则，支持关键词、@作者名或 ID、#来源，并检查转发正文。特别关注最多 50 人，另可建 5 个自定义本机分组，每组 50 人，仅过滤已加载的关注时间线。阅读记录默认关闭。开启后保留最近 20 条以及热门和关注各 10 条，已加载正文和一层转发文字各保留最多 8192 个 UTF-16 代码单元，超长处显示省略号。支持离线展开、搜索作者或正文、移除单条、清空全部。旧版 200 字记录仍可读，详情请求成功后可补全。未加载内容、评论及媒体仍需联网。关闭会清除三类记录和已存位置，保留屏蔽规则与本机分组。
- 合并同会话并发读取，延后表情目录恢复，按尺寸加载缩略图，统计缓存命中和下载。附件异步复制，批量保存沿用系统确认。画中画需设备支持并由用户主动进入。系统分享仅接收文本或链接，确认后追加到编辑器，发布仍需用户操作。
- 解析、临时文件管理、播放、排序与正文展示的职责见[代码组织指南](CODE_ORGANIZATION.md#阅读与媒体边界2026-12-16)。

## 本次实测

macOS、DevEco Studio、Node 24、Codex_Compose_QA 手机模拟器。沿用工程 SDK 和签名配置。

| 验证 | 观察结果 |
| --- | --- |
| UI 规范及检查器自测 | 221 个 ArkTS 文件、114 个尺寸资源，通过 |
| 资源与依赖检查 | 221 个模块、483 个字符串，未发现缺键或扫描范围内的循环 |
| Node 测试 | 15/15 |
| 清理后构建 | entry 默认包及 ohosTest 均成功 |
| 安装及 Hypium | 645 项通过，失败、错误、忽略均为 0，退出码 0 |
| 截图 | 前轮 13 类场景 57 张，本轮追加 10 张，抽查范围见 [UI 验收](UI_ACCEPTANCE.md) |
| 快捷入口 | 模拟器冷启动进入阅读管理，运行中接收新参数后进入热搜，未验证桌面添加卡片 |
| 实际游客读取 | 首次提示建立会话。经官方网页游客浏览返回并刷新，原生热门、评论、回复列表可见，滚动至回复底部并返回首页。未对照官方客户端核对回复总量 |

## 复跑与隔离

在根目录运行，DEVICE 指定已解锁的专用测试设备。传入设备会覆盖安装测试应用。截图夹具临时替换测试入口，不能与构建或测试并行。截图后曾观察到增量测试包缺模块，原生脚本已加入 clean。本地输出放在被忽略的 qa-local 或 ui-evidence，正式验收只保留脱敏结论。

```sh
node scripts/check-ui-spec.mjs
node scripts/check-ui-spec.mjs --self-test
node scripts/check-integrity.mjs
node scripts/check-test-registration.mjs
node --test scripts/tests/*.test.mjs
scripts/check-native.sh
node scripts/capture-ui-spec.mjs --device "${DEVICE:?}" --matrix --output qa-local/matrix
scripts/check-native.sh "${DEVICE:?}"
git diff --check
```

手动工作流 native-qa 仅允许默认分支，需要专用 macOS Runner 标签 weilan-qa、DevEco、签名环境、同级 HAR/keyline-icons 和变量 WEILAN_QA_DEVICE。未触发远端工作流。

## 性能验收方法

同机、同系统、同数据和缓存状态分别测旧包及新包。用 Profiler 记录进程冷启动到首条微博可操作时间，重复 10 次取中位数。固定滑动次数、速度及媒体分布，按相同帧统计口径比较掉帧率。相对降幅目标分别为 20% 和 30%。在应用启动后执行以下命令，并连续浏览、切换详情与媒体，记录每轮回到首页并静置后的内存和播放器实例数。进程变化时重新采样。

```sh
mkdir -p qa-local
node scripts/sample-performance.mjs "${DEVICE:?}" 1800 30 > qa-local/pss.csv
```

真机、登录账号与官方客户端未就绪。双账号真实切换、后台消息恢复、弱网上传、服务端分组、系统分享面板、相册写入、画中画、读屏、平板和折叠屏仍需专项验证。未执行真实发布或发送私信。

### 游客滚动抽测

模拟器热门流连续滑动，后续页一度要求建立会话，已加载内容保留。页尾复用游客入口，手动重试一次后错误控件消失，列表继续显示。未逐条核对新增 ID，不能保证服务端持续可用。

同一进程每 5 秒采样，60 秒共 13 个点。PSS 起始 320121 KiB，峰值 358210 KiB，末次 334553 KiB。包含分页异常和重试，原始数值保存在本机 qa-local/scroll.csv。该短测仅验证采样链路，未得到同机旧包基线、冷启动及帧数据或 30 分钟内存结论。


### 本地回归补充

- 首页隐藏或账号切换时保存已开启阅读记录的热门与关注流位置。重启后按 ID 查找，目标微博进入当前可见数据集后可使用返回入口。不会自动翻页寻找旧帖。
- 阅读管理从本地内容检索，不发送查询。单条删除同时移除历史和热门中的同一微博。异步落盘失败仅反馈给对应账号的最新写入。
- `node scripts/check-test-registration.mjs` 检查现有平铺测试目录、默认导入与具名测试入口、testsuite 内调用次数。检查已接入 UI Spec 工作流。
- `node scripts/performance-report.mjs qa-local/scroll.csv` 从采样文件汇总首末值、峰值和净变化。用上一轮 13 个采样点复算，PSS 净变化 +14432 KiB。没有将短采样视为泄漏结论。
- `node scripts/performance-report.mjs qa-local/before.json qa-local/after.json` 比较两次 Profiler 记录。每份 JSON 填写非空字符串 device、system、workload、cache，分别标识设备、系统、场景与缓存条件。coldMs 是至少 10 次冷启动毫秒值的数组，frames 与 dropped 分别是总帧数与掉帧数。工具以中位数和掉帧率计算相对降幅，旧包掉帧率为零时返回 null。对比算法通过受控样本验证，未采集真机前后数据。

### 后续专项复验

[持续浏览、多设备及读屏记录](ENDURANCE_LAYOUT_QA.md)补充了 30 分钟实测、平板和折叠屏原生窗口、系统屏幕朗读与后续缓存调整结果。先前的 60 秒抽测及未验列表保留为历史基线。

## P2 工程复核

- Node 24 的完整性检查覆盖主模块 ArkTS 静态相对导入与再导出，识别缺失模块、循环及 model、service、viewmodel、views、pages 五层之间的直接反向依赖。共享目录参与循环检测，不强行划入业务层级。动态路径和外部包仍依赖构建验证。
- 默认分支手动工作流新增 layout 和 endurance。专用模拟器须已解锁，layout 按实际窗口选择 12、10 或 8 列。endurance 运行固定数据滚动并采样 1830 秒，验证样本和滚动证据，内存趋势需另行判断。两项在任务摘要输出数值报告，原始截图和采样仅在运行器临时目录。截图、布局和持续浏览结束或普通失败后尝试重装常规包并执行 Hypium。若运行器中断，按[复跑说明](ENDURANCE_LAYOUT_QA.md#复跑)恢复。
- 本次本机检查通过 226 个模块、483 个字符串、114 个尺寸资源、73 个注册套件及 21 项工具测试。手机模拟器清理构建并安装两包，648 项 Hypium 通过，包括发布与评论响应优先保留主记录字符串 ID 的回归用例。
- 复核既有折叠屏合拢、展开和平板共 24 份布局及首次 62 对内存观测数据，仅确认检查器能处理原记录。未重新采集半小时数据，未触发远端任务。持续浏览结论仍以[原始验收记录](ENDURANCE_LAYOUT_QA.md)为准。

### P2 四个 UI 宿主拆分后复测

2026-12-16，macOS、DevEco Studio，Codex_Compose_QA 模拟器。原生临时入口恢复后，清理构建 default 和 ohosTest，两个签名 HAP 覆盖安装成功。Hypium 648/648，失败、错误、忽略均为 0。Node 22/22 项通过。UI 检查及自测通过，230 个 ArkTS 模块、114 个尺寸资源、483 个字符串和 73 个测试套件检查无问题。截图及未验范围见[视觉记录](UI_ACCEPTANCE.md#2026-12-16--p2-组件拆分回归)。

### P2 本机阅读增强

2026-12-16，macOS、DevEco Studio、WeilanPadQA 平板模拟器。临时测试入口恢复后清理构建主包和 ohosTest，两包安装成功，Hypium 655/655，失败、错误、忽略均为 0。新用例覆盖标题空间、分组去重及容量、账号切换、关注流缓存、旧数据迁移、清理期间迟到刷新和收藏转发搜索。Node 24 项通过。231 个 ArkTS 模块、114 个尺寸资源、499 个字符串、73 个注册套件检查通过。

原生界面抽查和本地交互见[视觉验收](UI_ACCEPTANCE.md)。[平板半小时采样](ENDURANCE_LAYOUT_QA.md)使用分组改动前的夹具，不作为本轮新功能内存基线。未进行真实登录、真实账号分组或真机媒体测试。自定义分组不请求微博服务端接口。

### P1 阅读交互复测（2026-12-16）

- 首页使用筛选后的稳定 ID 定位阅读位置，首尾辅助项映射到最近的微博。详情切换不同评论排序时复用评论定位。微博卡片按四行实际排版显示展开入口，服务端长文仍进入详情。搜索历史确认仅对打开弹窗时的账号和记录版本有效。
- DevEco Studio 本地 clean 后 default、ohosTest HAP 均构建并安装成功。WeilanPadQA 模拟器全量 Hypium 658/658 通过，无忽略项。新增验证操作栏布局阈值、阅读锚点和过期清空确认，扩展表情加载与回退长度测试。
- UI 检查及自测、232 个模块与 502 个字符串完整性、73 套测试注册、24 项 Node 测试和 git diff --check 通过。截图抽查、交互步骤与未验边界见 [UI 验收记录](UI_ACCEPTANCE.md)。

### 列表复用与滚动状态解耦（2026-12-31）

- 帖子卡片 `WeiboPostCard` 启用 `@ReusableV2`，各列表维持 `Repeat.virtualScroll({reusable:false})` 以使用组件级复用；卡片子树内持有资源的组件补齐复用生命周期：`CachedNetworkImage`、`AnimatedNetworkImage` 在 `aboutToRecycle` 释放、`aboutToReuse` 重新加载；`WeiboMediaTile`、`PostMediaContent` 恢复测量尺寸并重新登记图片变体；`AppVideoPlayer` 抽取激活/停用流程并在回收与复用时复位非装饰成员。
- 滚动状态不再作为列表项 builder 或卡片参数透传：`AppVirtualPagedList` 通过 `ScrollActivityState` 上报滚动来源，卡片按需读取以控制背景模糊与阴影的滚动降级；`itemContent` 统一为单参数 `RepeatItem<string>`。
- 本机验证（macOS、DevEco SDK）：`hvigorw --mode module -p module=entry@default -p product=default assembleHap` 构建通过；`node scripts/check-ui-spec.mjs`、`node scripts/check-integrity.mjs`、`node scripts/check-test-registration.mjs`、`node --test scripts/tests/*.test.mjs` 通过；`git diff --check` 通过。未执行真机/模拟器运行验收，复用后的图片复显、动图释放、视频播放与回收、编辑态与点赞状态重置、滚动光效切换均待真机复验。
- 复验方法：在已连接且解锁的真机上以同一份测试数据与网络条件抓取首页滑动 10 秒 Profiler 记录，对比改动前后的掉帧率与最长帧耗时（`node scripts/performance-report.mjs before.json after.json`，字段口径见上文）；人工滚动检查图片、九图、GIF、视频帖滚出再滚回、跨帖子复用是否错图或空白，编辑框/旋转状态不残留，点赞与评论数随对应帖子显示；开启卡片光效后确认滚动期间关闭、停止后恢复。

### 真机 10 秒滚动 Profiler 对比（2026-12-31）

- 设备与条件：PLR-AL00（7.0.0.130 SP6C130E130R7P3，120 Hz，vsync 8.39 ms）；关注流首页冷启动后等待 8 秒，以 `uinput -T -m 650 2000 650 800 250` 每 0.3 秒一次共 15 次连续上滑，同时 `hitrace -b 102400 -t 10 graphic ace` 采集，`trace_streamer -e` 解析后统计 `frame_slice` 中微博进程的 actual 帧。两版 HAP 均从干净提交构建：改动前 `c10893b`，改动后 `85e2fd2`，交替安装各测 3 轮。
- 口径：掉帧按相邻 actual 帧起点间隔超过 1.5×vsync 记一次卡顿，`dropped = Σ max(0, round(gap/vsync)-1)`，掉帧率 `= dropped/(frames+dropped)`；`cost` 为 actual 帧耗时。
- 三轮中位数：

| 指标 | 改动前 | 改动后 | 变化 |
| --- | --- | --- | --- |
| actual 帧数 / 平均 FPS | 1149 / 119.0 | 1152 / 119.0 | 持平 |
| 掉帧数 / 掉帧率 | 28 / 2.39% | 30 / 2.53% | 未改善（+5.9%） |
| 触发卡顿的间隔次数 | 15 | 22 | 略增 |
| 帧间隔 p95 / p99 / 最长（ms） | 9.95 / 15.48 / 75.35 | 10.61 / 14.46 / 71.25 | 基本持平 |
| 帧耗时 均值 / p95（ms） | 1.76 / 3.22 | 2.29 / 3.99 | +30.1% / +23.9% |
| 帧耗时 p99 / 最大（ms） | 10.69 / 24.36 | 5.45 / 13.79 | -49.0% / -43.4% |

- 结论：该机型 120 Hz 下两版均稳定在约 119 FPS，P0 的组件复用与滚动状态解耦未带来掉帧率改善；改动后长尾帧耗时明显收敛（p99、最大帧耗时约下降一半），但平均帧耗时上升约 0.5 ms，判断为 `@ReusableV2` 复用重置与子树 `aboutToReuse` 重载带来的固定开销。每轮均出现的单次约 70 ms 停顿在改动前后同时存在，且停顿前一帧 actual 耗时仅约 1.4 ms，说明该停顿不来自卡片重建，本次未采集 `sched` 类别故未能归因。
- 采样文件：`qa-local/scroll-p0-realdevice/summary.json` 与各轮 `beforeN.json`、`afterN.json`。该目录在工作区本地，不随提交入库。
- 未验边界：单设备、每版 3 轮、真实关注流内容随发布时间变化；未采集线程调度与图片解码细分，未覆盖 GIF/视频帖连续滚动、卡顿归因与内存表现。后续应先以 `sched` + `graphic` + `ace` 记录核对长停顿来源，再评估是否保留 `@ReusableV2` 部分（平均耗时回退而掉帧无收益）。
