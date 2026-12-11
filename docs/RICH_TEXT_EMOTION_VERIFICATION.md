# 微博阅读表情验证

日期：2026-12-11。

## 问题与实现

截图中详情正文的 `[浪]`、`[杰瑞]` 直接显示为文字。原 `SocialRichText` 仅支持普通 Span 与链接实体；`SocialTextParser.clean()` 还会删除仅 HTML 返回的表情图片而丢失 alt 标记。

- 复用 `WeiboRepository.composeEmotions()`、`ComposeAssistParser` 与现有无凭据公开 CDN 请求及 HTTPS 来源校验，不添加另一条网络请求链路。
- `SocialEmotionCatalog` 为阅读组件共享公开目录：并发请求合并、成功缓存24小时、失败冷却60秒，无后台定时器。此数据不含账号信息；组件销毁不清理其他组件仍在使用的共享目录。
- `SocialRichTextCache` 在普通文本片段内按目录标记拆分，更新目录时清理有界分段缓存，图片 URL 纳入稳定键；话题、提及、链接保持原实体目标和范围。
- `SocialRichText` 使用与文字同 fp 大小的内联 ImageSpan，复用超话字形的尺寸边界。目录失败或未知标记保留文字，图片加载报错后切换回原标记。
- HTML 清洗保留方括号表情 alt 内容，仍不执行 HTML 或脚本，也不采用 HTML 中的任意图片 URL。
- 已检查 `WeiboParser` 的帖子、评论、长文解析，以及 `WeiboPostCard` 的正文/转发、`CommentItemView` 的评论/引用展示；这些入口复用同一条修复链路。通知和私信中的纯文本展示不改为富文本。

目录沿用编辑页的可用表情集合；官方目录中 group 为 `_` 的隐藏表情不在当前集合中，仍保留文字。

## 验证

环境：本机 DevEco Studio SDK，工程原有兼容/目标版本与本机签名配置。

- 应用 `entry@default assembleHap`：BUILD SUCCESSFUL。
- 测试 `entry@ohosTest assembleHap`：BUILD SUCCESSFUL；新增 `SocialEmotionCatalog` 套件已在 `List.test.ets` 注册。
- 宿主执行已注册的 `SocialTextParser`、`SocialRichTextCache`、`SocialEmotionCatalog` 套件：28/28；平台能力与装饰器为桩，不替代原生 Hypium。
- 当日无凭据下载官方公开目录，沿用现有 Parser 解析287个可用表情，其中包含截图中的两个标记。
- UI 规范检查器自测、全量静态检查：通过。
- `git diff --check`、只读代码审查：通过。

本机证据：`test_data_20261211_richtext_emotions/` 中构建日志、宿主执行脚本/报告和公开目录。原生运行结果见后续记录。

### 原生视觉验收

HDC `127.0.0.1:5555` 手机模拟器，保留数据覆盖安装本次签名包。找到截图中同一作者、同一时间和正文的微博，修复前 `5555_before.jpeg` 显示原始标记；修复后 `5555_detail_verified.jpeg` 显示微博图案和杰瑞头像，邻接话题/@正文没有重叠。个人资料列表同样显示图片表情，点击正文话题进入对应话题流。

本次实际截图只覆盖当前手机窗口、当前字号和照片背景；320vp、600/840vp、1.3/1.75字号、中英文长文案、浅深色完整矩阵、评论/转发独立页面、图片加载失败时的原生切换及真实手机尚未逐项验收。故障降级与链接/话题分段已通过受控业务测试，但不能据此标记这些原生视觉项通过。

### 原生 Hypium

API26手机模拟器 `127.0.0.1:5555`，1280×2832像素，安装本次测试包后执行：

```bash
hdc -t 127.0.0.1:5555 shell aa test -b com.example.weibo -m entry_test -s unittest OpenHarmonyTestRunner -s class SocialTextParser,SocialRichTextCache,SocialEmotionCatalog -s timeout 60000 -w 120000
```

三个相关套件共28项：Tests run 28、Pass 28、Failure 0、Error 0、Ignore 0、OHOS_REPORT_CODE 0、TestFinished-ResultCode 0。日志为 `test_data_20261211_richtext_emotions/hypium-device.log`。这是相关套件专项回归，未运行完整默认套件，也未执行发布、评论、点赞等真实接口写操作。
