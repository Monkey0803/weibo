# 持续浏览、响应式布局与无障碍验证

2026-12-16，macOS、DevEco Studio、HarmonyOS 7.0.0 模拟器、Node 24。以下为调试包结果。模拟器、正式客户端、真实硬件的证据分别记录。

## 持续浏览

专用手机 Codex_Compose_QA。游客热门流加载了真实内容和视频。连续触摸滑动出现过两次 APP_INPUT_BLOCK，均报告输入等待超过 8 秒。一次随后出现系统桌面进程冻结。一次并行测试有 HDC 超时。主线程取样包含 epoll_wait，现有日志不能判定根因。**真实游客流连续浏览未通过**。

为了隔离网络、触摸注入和自动播放影响，另用测试入口挂载原生 HomeTabView 和虚拟列表，预置 120 条固定文字微博，每 4 条有一条转发，复用本地图标。在首尾之间按索引自动平滑滚动，每 2 秒发起一次，切换方向时不重启页面。计时与内存采样在宿主机完成。每次检查 PID、计数器和首个可见 ID，避免以应用静置代替浏览。未覆盖真实媒体、无限翻页和后台恢复。

### 初次完整运行

- 实际采样跨度 1830.059 秒，62 对观测点，同一 PID。末次计数器 866，61 个相邻样本对的首条可见 ID 均有变化。计划间隔 30 秒，实际最大间隔 44.298 秒。
- PSS 起始 122122 KiB，峰值 185175 KiB，结束 149561 KiB，净增长 27439 KiB。最终值低于峰值，后段中位数仍高于前段，不能认定长期内存已稳定，也不能仅凭这条曲线定位泄漏。
- 以下为实测时间窗口的中位数，最后 30 秒不计入六个完整窗口。ArkTS 堆列取自 hidumper 中 ark ts heap 的 PSS。

| 分钟 | PSS（MiB） | ArkTS 堆（MiB） |
| --- | ---: | ---: |
| 0–5 | 125.1 | 24.7 |
| 5–10 | 137.7 | 34.9 |
| 10–15 | 139.2 | 35.5 |
| 15–20 | 144.3 | 38.5 |
| 20–25 | 149.5 | 44.6 |
| 25–30 | 152.6 | 47.0 |

### 后续改动与复测

PostInteractionStore 在强缓存命中时复用状态，重复读取最近一条时跳过 Map 删除和重插。只对被淘汰且仍可能被详情引用的对象创建弱引用，按淘汰次数清理失效项。淘汰扫描遇到首个可用对象即停止，保留写入中和评论待确认保护。未把该处额外分配认定为冻结根因。

改动后前两次运行分别在约 19 分钟和 26 分钟后中断。前一次有 THREAD_BLOCK_6S，后一次模拟器日志出现 System is reset。保留独立文件，不拼接为一次连续运行。对应 647 项 Hypium 在平板模拟器通过，包括新增缓存回收、会话清理及写入保护测试。

第三次使用同一模拟器的无窗口模式，最后一次有效采样为 840246 ms，进程生命周期 895 秒，系统报告 THREAD_BLOCK_6S。主线程采样位于 ArkUI 的 PipelineContext::DetachNode、UINode::DetachFromMainTree 和 FrameNode::Layout。模拟器也记录了时钟偏移和宿主调用超时。该栈指出应重点复查滚动过程中卡片移出及布局成本，但不能证明由特定 ArkTS 代码、缓存或模拟器引起。没有修改列表复用策略来绕开问题，卡片本身持有弹层和媒体状态。三次复测均未产生合法的改动后半小时样本，不能归因或计算改善幅度。原始中断片段分别保存于本机 qa-local/endurance 下的 stopped-19min、stopped-26min、after。

## 多设备与无障碍

- WeilanFoldQA 使用 Mate X7 配置，合拢 1080 × 2444，展开 2210 × 2416。合拢 8 个场景，展开 7 个场景。隐私页合拢、展开、半开时进程号保持 4782，合拢时首页列宽 1080 px，展开后 1834 px，左右各 188 px。半开窗口与展开尺寸相同，不据此认定实体铰链遮挡已验证。
- WeilanPadQA 使用 MatePad Pro 13 配置，横屏 2880 × 1920，9 个场景。首页内容宽 1910 px，左右各 485 px。最终 24 张原生窗口截图覆盖首页、隐私、设置、个人资料、发布、详情和私信，并按设备补测外观和搜索。检查完整布局树中外层栅格比例、左右对称性、开关状态和横向边界。截图人工抽查，未逐页遍历所有滚动位置。
- 原生窗口模式不设置自定义密度。个人资料测试场景改为使用同正式页面一致的 ResponsiveContent。早期直接展示 ProfileContent 的截图不计入 24 张。
- 隐私、外观及缓存共用 SettingsSwitchRow。保留原生 Toggle 的选中语义和朗读标题，装饰图标及同名文字不单独获取无障碍焦点。开关标题随大字换行。
- 在专用平板开启系统屏幕朗读。主包验证返回按钮初始焦点、点选大字开关、向右滑动移至下一开关、双击启用后再关闭，布局树 checked 从 false 到 true 再回 false。测试包阅读页验证双击展开历史、离线阅读后出现收起和在线详情。标准自动化 doubleClick 未成功激活，改用间隔约 130 ms 的连续两次点击验证。测试后确认系统朗读已关闭。首次与手机并行时平板出现无响应，单独复测通过。未核听合成语音，未覆盖全部页面的焦点顺序。

## 复跑

使用已解锁、无私人数据的专用模拟器。命令会覆盖安装应用。截图和持续浏览使用临时测试入口，不能并行构建。切换到常规测试时用 scripts/check-native.sh 清理并重建。下例将输出保存在 Git 忽略的 qa-local。

```sh
node scripts/capture-ui-spec.mjs --build-only --output qa-local/fixture
node scripts/capture-ui-spec.mjs --fixture-dir qa-local/fixture --device "${DEVICE:?}" --native-window --screens feed,privacy,settings,profile,compose,detail,dm --output qa-local/native
# 按当前窗口断点选择 12、10 或 8
node scripts/check-native-layout.mjs qa-local/native 8
hdc -t "$DEVICE" shell aa force-stop com.example.weibo
hdc -t "$DEVICE" shell aa start -b com.example.weibo -m entry_test -a TestAbility --ps uiScreen endurance --pi uiWidth 0 --ps uiScale 1 --ps uiLanguage zh
sleep 8
node scripts/sample-performance.mjs "$DEVICE" 1830 30 --endurance >qa-local/pss.csv 2>qa-local/progress.csv
node scripts/check-endurance.mjs qa-local/pss.csv qa-local/progress.csv
hdc -t "$DEVICE" shell aa force-stop com.example.weibo
scripts/check-native.sh "$DEVICE"
```

检查器校验时长、配对、进程和活动证据，输出各时间窗中位数，不自动宣称无泄漏。原始数据见本机 qa-local/endurance，布局及焦点截图见 qa-local/devices 下的 tablet、fold-open、fold-closed 和 access。

## 最终回归

测试入口已恢复。重新清理并构建主包及 ohosTest 成功，构建结束时模拟器已断连，重启专用手机后重新安装两包并使用原脚本的测试命令和结果检查，647/647 通过，失败、错误和忽略均为零。另有 19 项 Node 检查通过。原生业务测试不替代长时稳定性结论。

## 2026-12-16 后续独立复跑

手机模拟器在第 4 个采样点执行 HDC pidof 超时，当次片段仅保留在 `qa-local/endurance/p2.ToKtVk1V`。WeilanPadQA 模拟器重启后，独立运行原有 120 条固定数据首页，屏幕保持唤醒。使用英文标题栏修复后的夹具，安装发生在本机分组和关注离线缓存改动之前。两次没有合并样本。

平板记录 `qa-local/endurance/pad.lZshFUN1` 共 62 对，跨度 1830.047 秒，同一 PID，计数器到 912。61 个相邻采样区间首条可见 ID 均有变化，最大间隔 32.287 秒。采样检查新增连续超过 60 秒未观察到位置变化时拒绝结果的规则。

| 分钟 | PSS 中位数 MiB | ArkTS 堆中位数 MiB |
| --- | ---: | ---: |
| 0–5 | 138.7 | 31.0 |
| 5–10 | 138.7 | 29.9 |
| 10–15 | 143.1 | 33.8 |
| 15–20 | 146.6 | 36.9 |
| 20–25 | 145.4 | 36.5 |
| 25–30 | 146.4 | 36.8 |

PSS 起始 122391 KiB、峰值 153388 KiB、结束 150229 KiB，净增 27838 KiB。后半段三个窗口波动较小。通过的是本次连续活动和采样完整性检查。不同设备不能直接比较降幅，本次未覆盖真实视频、无限翻页、游客触摸连续滑动或后续新增功能，仍无法排除长时内存风险。
