# 材质兼容改动检查与验证（2026-12-02）

## 范围与规则落实

检查原有 7 个材质暂存文件：AppSearch、SystemMaterialModifiers、Index、MaterialController、SettingsViewModel、SettingsAppearanceView、MaterialMap.test。按 AGENTS.md 阅读工程导航、UI 规范及现有尺寸/文字/角标实现，复用 MaterialController 与原有 ArkUI AttributeModifier、CustomDialogOptions 和系统弹窗组件。

使用 HEAD 加本批暂存内容的独立源码副本构建，不带入首页刷新、外观图标、列表/媒体等其他未暂存改动。本机签名仅使用被忽略配置，不进入提交。另附本报告和 UI_ACCEPTANCE 记录；不提交、不覆盖测试资料或其他工作区改动，完成校验后直接本地提交，不推送。

## 检查与同类处理

- API 26 的材质探测、构造和关闭哨兵由 MaterialController 统一守卫；不可用时保留原有控件样式。应用层使用稳定的 WeiboMaterialRuntimeState / WeiboMaterialComputeLevel，避免展示层直接访问高版本原生枚举。
- 按钮、Stack 和自定义弹窗通过公共桥接设置材质；沿用关闭时的 Material.empty、低算力 HDS 等级收敛及应用级 DISABLE 语义。没有增加 SDK、权限、尺寸资源或检查例外。
- 排查全部 systemMaterial 调用及 MaterialController 调用方。首页热搜、发布、刷新按钮已有守卫，补齐同文件通知按钮的遗漏；不带入旁边的首页刷新改动。设置预览和外壳提示弹窗复用同一弹窗桥接，AppSegmentButton 继续复用控制器。
- 在现有已注册的 MaterialMap 套件新增 2 项：API 探测与运行时版本一致、弹窗开/关转发不改变原 options。保留纯映射与其他用例，修正已有断言对低算力 ADAPTIVE、应用级 DISABLE 的遗漏；这是按生产合同补齐期望，不移除测试或放宽标准。
- 两轮只读代码复审通过。SDK 定义和编译器处理确认 apiAvailable 是兼容性守卫；未修改或绕过 Git hooks。

## 构建与回归

| 验证 | 最终结果 |
| --- | --- |
| 独立候选 entry@default / entry@ohosTest | 均 BUILD SUCCESSFUL |
| API 26 模拟器原生 Hypium | **280/280**，Failure 0、Error 0 |
| API 26 真机 PLR-AL00 原生 Hypium | **280/280**，Failure 0、Error 0 |
| Node 现有回归 | 10/10 |
| UI 规范自测与全量检查 | 通过，139 个 ArkTS 文件、110 个尺寸资源 |
| 实际控制器/桥接源码受控探针 | 24 组 API/支持/应用状态/算力组合、两种开关；API 23 路径不访问 uiMaterial 属性；按钮/Stack/弹窗转发及 HDS 收敛通过 |
| 暂存范围、差异空白、源码摘要及文档链接 | 通过 |

环境：本机 DevEco SDK/JBR/Hvigor，模拟器 OpenHarmony-7.0.0.105，真机 OpenHarmony-7.0.0.111，均 API 26。最终正常主包/测试包已恢复并启动 EntryAbility。中间新增测试遗漏 SDK 必需 builder 的编译问题已修正，表中仅记录最终结果。

探针加载实际 ETS 源码，平台边界使用替身，不等同于 API 23 原生系统验收。原生设备均报告组件 API 可用、材质支持、应用状态 DEFAULT、算力 EXQUISITE；不能把这两台设备当成 DISABLE 或低算力真机。

## 原生视觉与交互

隔离夹具复用生产 AppSearch、按钮材质 Modifier、弹窗桥接和 AppConfirmDialog。搜索及图标按钮放在 Navigation 标题栏这一材质支持区域；窗口与字体由原生配置调整。夹具无真实账号写操作，不改变生产数据或测试成功标准。

- 模拟器 6 场景：440vp/默认字体浅色；320vp/1.75 倍浅色、深色及英文环境；600/840vp 默认浅色。
- 真机 2 场景：440vp/默认浅色；320vp/1.75 倍深色。
- 各场景保存开/关截图，按钮点击计数依次为 1、2；其中 4 场景另捕获关闭材质后的原生弹窗并实际取消，共 **20 张 JPEG** 与匹配 UI 树。

控件保持可见和可点击，长占位按单行省略；弹窗正文保留滚动，取消可关闭。中英并列的合成长确认标签在窄屏大字体下按两行上限省略，不将该夹具当作生产文案的完整展示证明。600/840vp 夹具 Navigation 使用平台自动分栏，验证标题栏内控件，没有把夹具分栏宽度当作完整产品布局验收。

本次没有改布局尺寸，不重复角标矩阵。尚未执行 API 23 原生设备、不支持/低算力真机、应用 metadata 三态真实重打包矩阵、动态复杂背景下的完整沉浸光斑/模糊对照或功耗测量；不宣称所有设备材质效果相同。真实业务写操作未执行。

## 证据

`/Users/huxiaohui/.codex/visualizations/2026/12/02/weibo-material/` 保存最终构建/两端测试日志、UI 检查结果、24 组源码探针及脚本、20 张截图与 UI 树、场景 manifest、隔离夹具源及候选源码 SHA-256。不复制本机签名配置、证书或凭据。
