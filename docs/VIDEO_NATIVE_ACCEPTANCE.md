# 播放器原生交互验收（2026-12-02）

基线 `2d253886052c8cd0f760e526af7a9641976a2471`。本轮补验播放器职责治理后的真实控制器交互：实际播放、行内与全屏交接、横竖屏切换、进度恢复和离开清理均在专用 API 26 手机模拟器完成。未发现可确认的生产代码缺陷，本次仅提交验收文档及证据，不调整播放策略或资源生命周期。

## 环境与方法

- 专用实例 `Codex_Weibo_VideoQA6`，HDC `127.0.0.1:5555`，镜像实测 `OpenHarmony-7.0.0.105` / API 26；纵屏 1320×2232px（440×744vp），横屏 2232×1320px（744×440vp）。启动前解锁；结束后停止本任务实例及日志采集，不操作其他实例或手机。
- 从基线导出隔离副本，复用既有依赖、本机签名、生产 `AppVideoPlayer`、进度服务及 Preferences 存储。临时 ohosTest 页面使用共享 `NavPathStack`、同媒体双入口、挂载/卸载按钮和用户触发的延迟卸载按钮；没有执行 Hypium，也没有改动正式入口。
- 实际网络媒体为 [W3C 托管的 Sintel 预告片](https://media.w3.org/2010/05/sintel/trailer.mp4)，原生时长 52 秒；参考下载为 52.208333 秒、4,372,373 字节。访客身份，未输入账号、凭据或执行业务写操作；沿用 HTTPS 策略，没有放宽域名或安全检查。
- 首轮仅增加事件/所有权诊断日志，不改控制分支；末轮恢复逐字一致的生产组件后重新构建、安装并复验实际播放、旋转、全屏退出和卸载恢复。组件摘要、最终 QA HAP 摘要、截图及 UI 树摘要见 [manifest.json](qa/2026-12-02-video-native/manifest.json)。QA 页面和诊断代码只保存在本机证据目录，不纳入生产或测试源码提交。
- 使用 HDC 原生输入、`snapshot_display`、`uitest dumpLayout` 及原生媒体日志，分别核对画面、显示进度、窗口方向、写入者和控制器状态。控制栏隐藏、旋转后布局变化曾使驱动点击失效；修正驱动的可见 Video/父层级定位并重新操作，以截图和实际回调确认结果，不将点击命令返回当作通过。

## 交互结果

| 场景 | 操作与实际结果 | 证据 |
| --- | --- | --- |
| 实际行内播放/暂停 | 手动启动后画面和秒数持续变化，暂停停在 5 秒；末轮原版组件两帧中央视频区域 RGB 平均差约 84.70/78.66/60.72，支持真实画面变化 | [首帧](qa/2026-12-02-video-native/inline-playing-a.jpeg)、[后帧](qa/2026-12-02-video-native/inline-playing-b.jpeg)、[原版首帧](qa/2026-12-02-video-native/final-original-motion-a.jpeg)、[原版后帧](qa/2026-12-02-video-native/final-original-motion-b.jpeg) |
| 暂停进入全屏及旋转 | 暂停位置进入全屏不自动播放；全屏方向按钮切到横屏再回纵屏，12 秒位置不变 | [横屏 12 秒](qa/2026-12-02-video-native/landscape-verified.jpeg)；本机另有 `portrait-verified` 截图 |
| 播放中退出全屏 | 全屏实际播放后退出，行内从约 18 秒继续到 20 秒；末轮原版组件再次全屏往返，返回纵屏行内 37 秒并继续更新 | [原版退出](qa/2026-12-02-video-native/final-original-playing-exit-confirmed.jpeg)及同名 UI 树 |
| 暂停后从横屏退出 | 行内拖到 30 秒，全屏横屏续播到 33 秒后暂停退出；行内仍暂停 33 秒，方向、安全区与系统栏恢复 | [退出后](qa/2026-12-02-video-native/portrait-after-paused-exit.jpeg)及同名 UI 树 |
| 原生拖动与恢复屏障 | 对实际 Slider 点击，原生执行 Accurate seek；诊断轮目标 26 秒时先收到旧 16 秒更新，屏障保留，26 秒到达才解除；全屏随后恢复 26 秒 | [事件摘录](qa/2026-12-02-video-native/native-events.txt)中 `16:42:21`–`16:42:26` |
| 共享页面往返 | 根页 36 秒 → 同身份目的页 36 秒，目的页续播后返回根页 38 秒且暂停；重复观察不自动播放 | [返回根页](qa/2026-12-02-video-native/root-after-destination.jpeg)及同名 UI 树 |
| 卸载与重挂载 | 暂停卸载/重挂载恢复 33 秒；播放中卸载后无 Video 节点，重挂载恢复 41 秒且暂停；原版组件再次卸载并恢复 36 秒 | [播放中离开后恢复](qa/2026-12-02-video-native/after-active-leave-remount.jpeg)、[原版恢复](qa/2026-12-02-video-native/final-original-remounted-confirmed.jpeg)及同名 UI 树 |
| 后台及进程重启 | 行内播放到 12 秒按 Home，原生暂停；切回保持 12 秒暂停。主动强停后重新启动，实际 Preferences 恢复 12 秒且不自动播放 | [重启恢复](qa/2026-12-02-video-native/process-restart-restored.jpeg)及同名 UI 树；不保证强杀前未落盘数据 |
| 全屏播放中销毁宿主 | 用户先触发延迟卸载，再进入全屏横屏播放；约 16 秒销毁时保存并释放 writer，停止两个控制器，浮层关闭，恢复纵屏/系统栏，原生两实例均 stopped→idle 并完成 reset；此后至下次挂载未见有效进度更新 | [销毁前](qa/2026-12-02-video-native/fullscreen-before-host-destroy.jpeg)、[销毁后](qa/2026-12-02-video-native/fullscreen-host-destroyed.jpeg)、[事件摘录](qa/2026-12-02-video-native/native-events.txt)中 `16:42:00`–`16:42:20` |

末轮原版组件停留在已卸载页面，UI 树无 Video 节点，见 [最终状态](qa/2026-12-02-video-native/final-original-stopped.jpeg)及同名 UI 树。没有为满足验收新增“动图”标识或修改媒体展示。

## 检查、问题与边界

- 隔离 QA ohosTest 包三次构建成功；末轮原版组件为 `BUILD SUCCESSFUL in 4 s 807 ms`。本次没有改应用源码，不重复无关主包构建或默认 Hypium 全套；此前 454/454 两轮结果仍归属[完整原生回归记录](NATIVE_REGRESSION_VERIFICATION.md)，不当作本轮交互测试数。
- UI 检查器自测通过；完整工作区全量检查通过（170 个 ArkTS 文件 / 110 项尺寸资源）。工作区含其他任务改动，此结果单独记录，不表示那些改动已完成视觉验收。文档链接、证据摘要及 `git diff --check` 通过。
- 平台日志有对已暂停控制器重复 pause 的状态诊断；实际暂停、退出、恢复正常，未见本轮播放器 `onError`。未据此改变既有暂停/清理顺序，也不宣称全部系统日志零错误。
- 本镜像未观测到独立的 `.onSeeked` 回调；恢复由生产代码已有的 `.onUpdate` 目标匹配路径确认。初版诊断曾把共用恢复处理方法误标为 `native.seeked`，已改为 `restore.check` 并单独标记真实回调后重验；提交摘录使用修正后的日志。实际 seek/恢复行为已通过，独立 `onSeeked` 事件交付仍属未观测，不能写为通过。
- 旋转覆盖播放器方向按钮触发的真实窗口横竖屏变化；未验物理重力传感器、真机硬解/音频输出、平板/折叠屏或 840vp 跨断点、全部字号/主题/长文案矩阵。此轮没有更改布局，不扩展为全量视觉验收。
- 使用公开 HTTPS 视频，不代替真实微博 CDN、签名过期、弱网/断网、账号切换或所有媒体格式验收。进度 writer 的释放及原生 stop/reset 是本轮资源清理证据，不等同于内存泄漏或长期资源压力测试，也不表述为调用了 `AVPlayer.release`。

完整原始截图、UI 树、日志、构建日志、隔离 QA 页面和诊断副本保存在本机 `test_data_20261202_video_native_interaction/`；提交仅保留上述无账号数据的关键证据。相关职责与存储规则见 [播放器治理验证](VIDEO_PLAYER_GOVERNANCE_VERIFICATION.md)、[视频进度共享](VIDEO_PROGRESS.md)。

## 后续真机真实微博视频复验

`3a144ab` 基线在 PLR-AL00 / API 26 正式入口使用真实微博 CDN 视频，已补验播放、全屏交接、用户实际转动手机的重力横竖屏、跨页面/后台进度恢复和播放中离开清理。上述本轮对应的真机/重力/CDN 未验项由[真机记录](VIDEO_REAL_DEVICE_ACCEPTANCE.md)补齐；独立 `onSeeked` 事件、其他媒体与网络矩阵等边界仍分别保留。
