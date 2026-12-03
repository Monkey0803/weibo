# 真实微博视频真机验收（2026-12-02）

基线 `3a144ab`，PLR-AL00 / API 26。正式 `EntryAbility` 中的真实微博视频已通过实际播放、行内/全屏切换、用户实际转动手机的重力横竖屏、跨页面与后台进度恢复、播放中离开详情的清理验收。本轮未发现可确认的生产代码缺陷，仅提交记录与脱敏证据，不修改播放行为或资源生命周期。

## 环境与范围

- 从基线导出隔离生产副本，复用现有依赖、SDK 和本机签名；主 HAP `BUILD SUCCESSFUL in 8 s 895 ms`，普通覆盖安装，不清账号或应用数据。包摘要见 [manifest.json](qa/2026-12-02-video-real-device/manifest.json)。未安装临时 QA 页面或替换播放器，没有混入其他工作区改动。
- 使用原有账号状态正常浏览首页热门列表及详情。选取“大河报”的公开视频帖，界面主题为“张雪峰女儿最新发声”，原生时长 16 秒；生产客户端解析并播放 `f.video.weibocdn.com` 的真实 HTTPS 资源。媒体路径及进度键摘要用于关联各入口，签名参数不进入证据；不将帖子内容作为本报告的事实判断。
- 复用 `AppVideoPlayer`、`InlineVideoCoordinator`、共享进度/Preferences、方向与系统栏恢复、导航布局锁。采集 HDC 原生截图、脱敏 UI 树和限定媒体日志；只在微澜前台截取，不操作其他应用，不读取账号凭据，不执行点赞、评论、关注、发布、收藏、分享或保存。
- 纵屏 1316×2832px，横屏 2832×1316px。重力步骤由用户实际横放、转回竖放并分别回复确认，未点击播放器旋转按钮，未发送强制方向或传感器模拟命令。首次横放仍采到竖屏；提示检查系统“自动旋转”后，用户确认已自动转横屏，并采到相应真实窗口。不能据此断言原开关状态；未由脚本修改系统设置，已提示用户如曾临时开启则恢复原设置。

## 实际结果

| 项目 | 操作与结果 | 证据 |
| --- | --- | --- |
| 真实行内播放/暂停 | 点击播放后画面和进度持续变化，暂停为 7/16 秒；排除工具条的画面 ROI 两帧平均 RGB 差为 28.65/23.62/21.32 | [首帧](qa/2026-12-02-video-real-device/real-inline-motion-a.jpeg)、[后帧](qa/2026-12-02-video-real-device/real-inline-motion-b.jpeg)、[暂停](qa/2026-12-02-video-real-device/real-inline-paused.jpeg) |
| 暂停进入全屏 | 行内 7 秒暂停 → 全屏仍为 7 秒暂停，没有自动启动 | [全屏](qa/2026-12-02-video-real-device/real-full-paused.jpeg) |
| 重力横屏与竖屏 | 用户实际转动手机，窗口先变为 2832×1316，再回 1316×2832；同一 7 秒画面保留，转回后的 Slider 仍为 7 秒；退出后恢复原列表、系统栏和滚动位置 | [横屏](qa/2026-12-02-video-real-device/gravity-landscape-confirmed.jpeg)、[竖屏](qa/2026-12-02-video-real-device/gravity-portrait-confirmed.jpeg)及同名 UI 树；出现系统通知横幅的横屏控制栏截图排除出提交证据 |
| 列表进入详情 | 从原卡片打开“查看全文”，详情同一媒体恢复 7 秒且暂停 | [详情](qa/2026-12-02-video-real-device/detail-restored.jpeg)及同名 UI 树 |
| 全屏实际播放与退出 | 在详情对实际 Slider 调到较早位置，全屏手动续播，画面 ROI 两帧 RGB 差 19.62/19.47/22.70；约 9 秒退出，行内继续更新到 10、11、12、13 秒 | [全屏首帧](qa/2026-12-02-video-real-device/real-full-motion-a.jpeg)、[后帧](qa/2026-12-02-video-real-device/real-full-motion-b.jpeg)、[行内继续](qa/2026-12-02-video-real-device/real-inline-playing-exit.jpeg)、[事件摘录](qa/2026-12-02-video-real-device/native-events.txt) |
| 播放中离开详情及恢复 | 播放中按系统 Back 返回原列表，同视频显示 13 秒并保持暂停，再观察仍为 13 秒；视频卡片仍位于 `[94,1140][1222,1854]`，页签与列表返回位置保留 | [返回列表](qa/2026-12-02-video-real-device/list-after-detail-play.jpeg)及同名 UI 树 |
| 详情资源清理 | `18:21:42.285` 释放详情 writer `owner=2`；对应原生播放器 `0xC1DA40` 随后 stopped→idle，reset 线程完成；直到后续主动播放，没有该 writer 的继续写入 | [事件摘录](qa/2026-12-02-video-real-device/native-events.txt)；列表保留的播放器按既有所有权保持暂停，不要求销毁共享或仍挂载的资源 |
| 后台恢复 | 列表调回较早位置并播放，按 Home 后暂停；重新打开微澜显示 3 秒，继续观察仍为 3 秒暂停，未自动播放 | [后台恢复后稳定状态](qa/2026-12-02-video-real-device/real-background-stable.jpeg)及同名 UI 树、[事件摘录](qa/2026-12-02-video-real-device/native-events.txt) |

## 验证与未验边界

- 隔离主 HAP 构建、安装及上述真机旅程实际完成。UI 检查器自测、全量检查通过（完整工作区 170 个 ArkTS 文件 / 110 项尺寸资源）；本轮文档链接、证据摘要及 `git diff --check` 通过。没有应用源码变化，不新增单元用例、不重复无关默认 Hypium 全套；历史测试数字归属各自验证记录。
- 本轮复验未见播放错误 UI。原生服务存在对已暂停/已准备实例重复 pause 的状态诊断，实际暂停、退出、恢复及释放正常；不把所有系统日志描述为零错误，不为消除诊断改变既有清理顺序。
- 结论对应此真机、生产包和该真实 CDN 视频，关闭此前模拟器报告中的相应真机/真实微博 CDN/重力交互未验项；不扩展为全部设备、媒体格式、签名过期、弱网断网、全主题字号矩阵或长期内存/功耗测试。未独立测量音频输出，也未本轮执行强停重启、账号切换或多视频竞争矩阵。
- 实际 seek 与进度恢复通过；未对生产包增加诊断，不宣称独立 `.onSeeked` 回调已被观测。原生 stopped/idle/reset 与 writer 释放证明本轮离开清理路径，不等同于直接调用 `AVPlayer.release` 或完成内存泄漏验收。
- 结束时真机停在微澜原视频卡片，竖屏、1×、3 秒暂停，原页签与返回位置保留，系统栏恢复；本任务日志采集已停止。没有增加“动图”标识，没有更改主题、字体、账号或清理缓存。

完整本机证据位于 `test_data_20261202_video_realdevice/`；提交仅选取无通知内容的截图、脱敏 UI 树、关联事件和摘要。播放器职责、模拟器轮次及存储规则分别见[治理记录](VIDEO_PLAYER_GOVERNANCE_VERIFICATION.md)、[模拟器交互记录](VIDEO_NATIVE_ACCEPTANCE.md)、[视频进度共享](VIDEO_PROGRESS.md)。

## 后续互斥与强停补验（2026-12-03）

真实不同视频同时可见时的双向播放互斥、暂停后强停恢复 16 秒、播放中强停后恢复已落盘的 15 秒已完成，见[真机补验](VIDEO_MUTEX_RESTART_ACCEPTANCE.md)。本轮对应未验项由该记录补齐；真实双账号隔离因用户没有第二账号仍未验，其他设备、网络与长期资源矩阵保持独立。
