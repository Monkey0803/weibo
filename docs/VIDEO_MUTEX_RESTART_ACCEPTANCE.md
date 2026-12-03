# 真机多视频互斥与强停恢复验收（2026-12-03）

基线 `5ce0d2d`，PLR-AL00 / API 26。真实微博视频的双向播放互斥、暂停落盘后强停恢复、播放中直接强停后的定期保存恢复已通过。没有第二个真实账号，**账号切换隔离未执行**；取消添加后已核对原账号和其进度恢复。未发现可确认的生产代码缺陷，本次只提交验收记录和脱敏证据。

## 环境、复用与媒体

沿用上一轮安装的正式 `EntryAbility` 生产包，没有添加临时页面或修改源码。`3a144ab` 安装来源与本轮 `5ce0d2d` 的 `entry/src/main` Git 树均为 `0a9b63d3d70420d39c6af7364a303574b0c076a2`；本机产物摘要见 [manifest.json](qa/2026-12-03-video-mutex-restart/manifest.json)。尝试读取设备安装包摘要被权限拒绝，未绕过权限，因此该摘要仅作为本机安装来源参考，不表述为现场读取验证。

复用 `AppVideoPlayer`、`InlineVideoCoordinator`、`VideoProgressService`、进度绑定与原 Preferences 存储，以及 `AccountsPageView`/`AuthViewModel`/`AccountManager` 的添加与取消流程。未读取 Cookie、Token、保险库或密码；未清数据、移除账号或执行业务写操作。登录页打开前停止采集，用户明确没有第二账号后直接返回取消，没有采集登录输入。

三条媒体均由正式首页/搜索接口解析，实际通过 `f.video.weibocdn.com` HTTPS 播放：

| 标识 | 定位方法 | 原生时长 / 身份 |
| --- | --- | --- |
| 恢复参考视频 | 搜索“三甲医生回应不建议长期穿同一双鞋”，钱江视频结果；仅作为定位词，不采纳帖子中的医学说法 | 25 秒，路径尾 `h6X21pZflx08CQllsyWA010412008qp40E010.mp4` |
| 互斥 A / 播放中强停 | 搜索“搞笑视频”，小朱观地球的床垫视频 | 63 秒，进度键摘要 `o:e726d1a45326` |
| 互斥 B | 同搜索页下一条，学长爱互联网冲浪的视频 | 258 秒，进度键摘要 `o:0a67270fbba6` |

媒体路径不含签名查询参数，完整关联及文件 SHA256 见 manifest。所有验收截图来自微澜前台；未用模拟媒体、虚构账号或修改业务数据替代真实验收。

## 逐项结果

| 检查 | 实际操作与结果 | 证据 |
| --- | --- | --- |
| 暂停后强停重启 | 25 秒视频实际播放并暂停到 16 秒；`aa force-stop` 后进程不存在，重新启动 PID 从 `36150` 变为 `39135`；重新搜索同一媒体路径，恢复 16 秒并持续暂停 | [暂停前快照](qa/2026-12-03-video-mutex-restart/restart-paused-before.jpeg)、[重启后稳定状态](qa/2026-12-03-video-mutex-restart/restart-restored-stable.jpeg)、[进程记录](qa/2026-12-03-video-mutex-restart/restart-process.json)及相应 UI 树 |
| 不同视频双向互斥 | A、B 同时可见，未滚动离开 A；启动 A 后双击 B 的可见画面，A 从播放转为 4 秒暂停，B 更新到 1–6 秒；再双击 A，B 的原生实例暂停，A 从 4 秒续播到 11 秒，最后手动暂停 | [A 播放](qa/2026-12-03-video-mutex-restart/mutex-a-playing.jpeg)、[B 启动后 A 暂停](qa/2026-12-03-video-mutex-restart/mutex-b-start-a-paused.jpeg)、[A 续播后 B 暂停](qa/2026-12-03-video-mutex-restart/mutex-a-resumed-b-paused.jpeg)、[事件摘录](qa/2026-12-03-video-mutex-restart/native-events.txt) |
| 排除可见性与自然结束混淆 | 切换期间 A 的完整视频区域 `[94,978][1222,1692]` 保持可见，B 可见区域从 `[94,2452]` 延伸至屏幕底部；两条均远未结束。原生日志显示 A 的 `0xF80640` 与 B 的 `0xF7DE40` 交替 playing/paused，写入者随不同媒体切换，不是靠滚动隐藏 A 或视频播完实现互斥 | [B 播放期间 A 位置稳定的 UI 树](qa/2026-12-03-video-mutex-restart/mutex-b-playing-a-stable.json)、[事件摘录](qa/2026-12-03-video-mutex-restart/native-events.txt)中 `10:16:32`–`10:16:53` |
| 播放中直接强停 | A 从 11 秒继续播放，未暂停就强停；旧进程最后原生进度为 17 秒，新 PID `41995`。重新搜索同一媒体，原生 prepared 记录 `saved=15`，界面恢复 15 秒并暂停，后续稳定观察仍 15 秒；落后最后更新 2 秒，与现有定期保存窗口一致 | [强停前播放画面](qa/2026-12-03-video-mutex-restart/active-kill-playing-before.jpeg)、[恢复界面](qa/2026-12-03-video-mutex-restart/active-kill-restored.jpeg)、[稳定读数](qa/2026-12-03-video-mutex-restart/active-kill-stable.json)、[进程与读数](qa/2026-12-03-video-mutex-restart/active-kill-process.json)、[事件摘录](qa/2026-12-03-video-mutex-restart/native-events.txt) |
| 账号切换隔离 | 本机只有一个已保存真实账号，用户明确没有第二账号；未执行两个真实账号间的同视频不同进度、旧响应隔离及切回恢复验收，不能标为通过 | [状态记录](qa/2026-12-03-video-mutex-restart/account-isolation-status.json) |
| 取消添加后的恢复 | 返回取消添加，前后账户列表均只有原账号；本机比较账号标签一致，不导出账号 ID。原账号的 25 秒参考视频仍恢复 16 秒，未清除账号或进度。此项不是双账号隔离的替代证明 | [原账号进度保留](qa/2026-12-03-video-mutex-restart/original-account-progress-retained.jpeg)、[状态记录](qa/2026-12-03-video-mutex-restart/account-isolation-status.json) |

## 检查和剩余边界

- UI 检查器自测、完整工作区全量检查通过（170 个 ArkTS 文件 / 110 项尺寸资源）；文档链接、证据摘要、脱敏与 `git diff --check` 通过。本轮没有改应用源码，不重复无关构建、Hypium 或全视觉矩阵；历史构建与测试结果保持原轮次归属。
- 播放中强停恢复验证的是已落盘状态，不保证保留系统强杀前尚未完成的写入。强停前控制栏已自动隐藏，17 秒取自原生进度日志，未把缺失 Slider 节点当成零进度；恢复 15 秒由原生 prepared 和 UI 树共同确认。
- 原生服务对未播放/已暂停实例出现重复 pause 状态诊断；实际互斥与恢复通过，不因此改变既有暂停保护。未独立测量声音混音、帧率、功耗或长期资源压力，不扩展为全部设备、网络、媒体格式及并发组合通过。
- 账号隔离仍需要第二个真实账号；后续应在两个账号中定位同一官方媒体，分别保存不同位置，执行切回与旧回调失效验收。既有受控账号测试不作为本轮真实双账号结果。
- 结束时恢复原账号，微澜停留在参考视频的搜索结果、16 秒暂停；日志采集已停止，无推送。原始本机证据保存在 `test_data_20261202_video_isolation/`（任务从 12 月 2 日延续至 3 日）；提交不包含账户列表、登录页面、凭据或未脱敏 URL。

既有行为与验收入口见[视频进度共享](VIDEO_PROGRESS.md)、[上一轮真机验收](VIDEO_REAL_DEVICE_ACCEPTANCE.md)。
