# 超话统一展示

日期：2026-12-10。

## 行为与实现

同一条微博可能在列表接口提供「超话图标 HTML + 名称」，在详情接口提供 `#名称[超话]#`。复用 `SocialTextParser` 将两种形式标记为超话，保留正文和实体索引；`SocialRichTextCache` 仅转换展示分段，`SocialRichText` 统一显示本地超话图标和纯名称。普通 `#话题#` 保留原样，复制正文仍使用原始文本。

`SocialTextEntity` 新增默认 `false` 的 `isSuperTopic` 构造参数及只读字段；现有实体类型和导航协议保持兼容。缓存键和虚拟行分段键包含该字段，避免同文字在普通话题与超话之间切换时复用旧视图。确认超话锚点对应原始标记时覆盖完整区间，完整 URL 的解析优先级保持不变。

超话点击沿用 `SocialEntityActionService` 的话题搜索入口，实体 query 仅为名称；例如“猫”形成现有搜索 query `#猫#`、topicName `猫`。`TopicPostMatcher` 同时匹配普通标记、超话标记及 HTML 解析所得的同名话题实体，避免搜索结果被精确筛选误删。没有新增超话专属页面。

图标源为 `design/icons/source/supertopic.svg`，沿用根 `icons.yaml` 的 DNA 和 draw-icons build 流程生成 SVG，再同步应用本地 media。内联 `ImageSpan` 无法嵌入 `AppIcon` 自定义组件，因此直接引用同一资源管线产物；图标按主题色着色，字号尺寸例外见 [UI 规范](UI_SPEC.md)及 `ui-size-exceptions.json`。

## 检查与覆盖

- 共用调用方：帖子列表与详情、转发正文、评论与回复、用户行及资料简介；没有建立页面专用解析分支。
- 回归套件沿用已注册的 `SocialTextParser`、`SocialRichTextCache`、`TopicPostMatcher`，新增 HTML/原始标记混合、重复超话、普通话题及链接混排、URL 中的标记、空名称、缓存身份变化和精确筛选用例。
- UI 检查器自测、全量 UI 检查及 `git diff --check` 通过；图标生成通过并检查实际尺寸预览。

## 原生验收与边界

环境为 HDC `127.0.0.1:5555`，设备型号返回 `emulator`。沿用本机 DevEco SDK、工程目标 SDK 和本地签名配置；初次构建因 `DEVECO_SDK_HOME` 无效失败，改用现有 DevEco SDK 路径后构建成功，没有变更工程配置。

共用 `SocialRichText` 的临时原生受控页验证了原始标记、HTML 链接、重复超话、普通话题、提及、URL 及 SECONDARY 引文样式。实际截图覆盖以下代表组合，并非全部维度的笛卡尔积：

| 内容宽度 | 字号 | 明暗 | 语言 | 主题色 |
| --- | --- | --- | --- | --- |
| 320vp | 1 | 浅 | 中文 | 粉 |
| 440vp | 1 | 浅 | 中文 | 粉 |
| 440vp | 1.3 | 浅 | 英文 | 蓝 |
| 320vp | 1.75 | 深 | 中文 | 粉 |
| 600vp | 1.3 | 深 | 英文 | 蓝 |
| 840vp | 1.75 | 浅 | 中文 | 粉 |

320vp 指内容容器宽度，模拟器因密度上限实际窗口为330vp；320vp/1.75字号场景仅截图确认首屏的 RAW/HTML，下方混排和引用未另行滚动截图。

逐张复核：两种数据形式均显示同色图标与纯名称，普通话题保留井号，重复实体及长名称正常换行。首轮发现图标的颜色矩阵偏移导致发白，改用本机 SDK 支持的 DrawingColorFilter + SRC_IN 后复拍关闭；失败截图不作为最终通过证据。图标和 HTML 名称各自点击后，捕获到现有路由的 `query=#猫#`、`topicName=猫`。

主应用与默认测试 HAP 均构建成功；完整原生 Hypium **520/520**，Failure/Error/Ignore 均为 0，`OHOS_REPORT_CODE=0`、`TestFinished-ResultCode=0`。未删除或跳过测试。临时测试页与 TestAbility 按字节恢复，正式 HAP 重新构建安装。

本机证据目录为 `test_data_20261210_supertopic/`，包含 `manifest.json`、六组布局/截图、`final-click-*-result.json`、构建日志及 `hypium-final.txt`。未验证真实微博接口返回、账号相关服务端操作、真机、照片背景变体、所有页面及完整字体/主题组合；控件受控验收不等同于真实接口详情页验收。
