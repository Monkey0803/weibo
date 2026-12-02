# 图片缓存与浏览验收（2026-12-02）

原始截图、UI树、构建日志和HAP在本机同目录保留，未纳入源码提交；文中截图名称用于本地核对。

本目录只收录合成图片夹具与专用模拟器设置截图、UI树和相关测试/构建报告，不包含并行视频QA、RSS页面、用户照片背景、凭据或真实业务写操作。

## 环境与证据边界

- HarmonyOS emulator 7.0.0.107，原生1320×2232；默认440vp/1×浅色。窄屏夹具请求320vp，但custom density上限4，实际为330vp/1.75×深色，不能证明真实320vp。
- 图片夹具使用生产组件和真实ImageKit解码，预写单图1200×900、长图600×6000 PNG及GIF到本地缓存；这些截图不证明真实CDN可用性或网络性能。
- 模拟器端口会在重启后重分配。非标准设备bridge端口11111最终避免与并行任务争用。父任务记录主机10逻辑核心、负载782，专用guest softdog重启/断连；最终待验场景因此停止，不能标通过。
- 外部模拟器曾被本次临时关闭的缓存开关已恢复ON并返回launcher；本目录不收录外部应用页面。

## 已实际验证

| 项目 | 结果与原生证据 |
| --- | --- |
| 设置与清理确认 | 三档画质、100/300/500 MB、缓存ON/OFF可选择；确认弹窗（本机 `../screenshots/clear-dialog-5559.jpeg`）文案和按钮完整；取消（本机 `../screenshots/clear-cancel-5559.jpeg`）没有清理结果；确认（本机 `../screenshots/clear-confirmed-5559.jpeg`）显示已清理/待释放/失败大小。本次缓存为空。 |
| 持久化 | 强停重启后仍为节省流量/100 MB/OFF：原生截图（本机 `../screenshots/persistence-5559.jpeg`）。结束恢复均衡/300 MB/ON：截图（本机 `../screenshots/settings-restored-5559.jpeg`）。 |
| 首次进入图片 | 修复取消请求复用后，无需重试显示清晰图：截图（本机 `../screenshots/fixed-single-open.jpeg`）。 |
| 双击缩放/复位 | 放大（本机 `../screenshots/single-zoom.jpeg`）、复位（本机 `../screenshots/single-reset.jpeg`）已观察；发生于最终PanGesture修复前，不替代最终版本手势验收。 |
| 长图适宽阅读 | @LocalBuilder修复后，起始（本机 `../screenshots/final-reader.jpeg`）、滚动后（本机 `../screenshots/final-reader-scroll.jpeg`）从long0~800移动至long600~1200，返回完整预览（本机 `../screenshots/final-reader-exit.jpeg`）成功。 |
| 深色大字体 | 330vp/1.75×的缩略图（本机 `../screenshots/final-narrow-home.jpeg`）、单图（本机 `../screenshots/narrow-dark-single.jpeg`）、长图阅读（本机 `../screenshots/final-narrow-reader.jpeg`）渲染；未验最终版本完整窄屏矩阵。 |

同名`.json`是每张截图对应的原生UI树。

## 最终修复尚未运行重测

- 横滑：最终PanGesture在适配尺寸下拒绝识别的修复已编译，未原生重测。修复前证据（本机 `../screenshots/private-swipe-long.jpeg`）仍显示QA index0，不能当作成功截图。
- 九图：最终显式1/2/3行模板、禁止内滚的修复已编译，未原生重测。修复前证据（本机 `../screenshots/private-nine.jpeg`）只有第一行三张占满网格。
- GIF：首帧橙色（本机 `../screenshots/private-gif-a.jpeg`）可见；取第二帧时guest断连，不能证明动画播放。
- 长图底部末尾偏移的最终调整已编译，未验证最后像素能滚到工具条上方。

## 测试、构建、静态检查分别记录

- [原生图片测试](native-image-16.txt)：16/16，0失败、0错误，包含真实磁盘重启与原生解码；这是新增最终两项回归之前的执行。
- [主机逻辑测试](host-image-17.txt)：17/17，包含后来新增“取消中的任务不被新消费者复用”“系统淘汰后占用刷新”两项回归；主机执行不替代Hypium设备执行，且不含原生磁盘测试。
- 最新18项图片原生测试未运行，环境阻塞；不得将16原生+17主机合并声称最新18原生通过。
- 主包构建（本机 `application-build.log`）、测试包构建（本机 `test-build.log`）均BUILD SUCCESSFUL。
- [UI检查器自测](ui-self-test.txt)、[全量UI检查](ui-check.txt)通过，后者159个ArkTS文件/110个尺寸资源。
- 更完整机器可读状态见[验收矩阵](acceptance-matrix.json)。

## 未验证

真实320vp、600/840vp、1.3字号、完整中英文/长文案/浅深色矩阵；非空缓存及正在使用资源的设备清理；真实CDN、弱网/离线网络状态、账号切换、相册保存与分享；最终横滑/九图/GIF动画和长图最底部；优化前后耗时、请求数、流量、内存与帧率对比。当前结果不对上述项目作通过或性能增幅承诺。
