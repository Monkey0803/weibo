# 发布页边距调整验证

日期：2026-12-11。

## 实现与复用

正文水平边距仅由 ComposePageView 的 Scroll 负责，左右各12vp。复用 EmotionTextEditor，通过可选 editorInsets 显式取消发布页原生编辑器内边距，外层保留上下16vp padding。其他评论、转发、私信调用不传该参数。

附件复用 AppIconButton、28vp compose_remove_surface_size 和44vp原生命中区；新增 surfaceAlignment 默认居中，仅发布页缩略图使用 TopEnd，结合原有4vp margin 使背板距缩略图上、右边缘各4vp。未更改删除回调、禁用条件、触摸拦截或读屏标签。检索了全部 EmotionTextEditor、surfaceSize、surfaceColor 调用及其他 TopEnd 布局；不调整语义不同的预览页工具栏。

## 已执行

- 本机 DevEco SDK 主 entry HAP（当时完整工作区，非仅暂存快照）：BUILD SUCCESSFUL（本机证据 test_data_20261211_compose_spacing/main-build.txt）。保留工程已有 BuilderParam 和外部 HAR 配置警告。
- UI 检查器自测通过（ui-self-test.txt）。
- 全量 UI 规范检查通过：206个 ArkTS 文件、114个尺寸资源（ui-check.txt）。
- git diff --check 通过。
- 独立代码审查无阻断发现；核对完整命中区、默认居中、其他编辑器调用和共享组件兼容路径。
- 纯布局调整，不增加镜像实现的业务单元测试；未运行 Hypium 业务套件。

## 原生验收

专用 Codex_Compose_QA API26 模拟器（本轮启动，HDC 127.0.0.1:15561）成功安装主HAP。启动 EntryAbility 返回10106102：设备锁屏，开发者模式不能自动解锁。首次 dumpLayout 在启动期间失败，安装后重取成功，层级为 com.ohos.sceneboard，证据 start.json；遵循工程要求未解锁。随后使用官方 -stop 命令成功停止本轮模拟器，未操作其他两个共享目标。

本轮实际正文间距、删除圆背景位置、透明边缘删除、禁用态、表情输入、键盘避让及320vp/常规手机/600与840vp/放大字号/浅深色截图均未完成，不标通过。构建及静态检查不代替视觉和点击验收；未执行真实上传或发布。

## 工作区

提交范围仅包含发布页正文水平边距、附件删除背景定位及必要的28vp背板参数/资源；保留其他未提交改动。本机日志与设备层级位于 test_data_20261211_compose_spacing/，不纳入提交。
