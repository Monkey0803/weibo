# 表情阅读与编辑补全验证

日期：2026-12-11。

## 实现与复用

- 发布、评论、转发和私信输入统一使用 `EmotionTextEditor`；发送、草稿、字符计数与限长仍使用原始 `[表情名]` 纯文本，不把图片或原生富文本对象写入业务模型。
- `EmotionEditorDocument` 复用原有富文本分段；`ComposeTextEditing.boundary` 统一 UTF-16 代理对边界。原生图片是一个编辑单元，纯文本选区映射支持连续表情、换行及 Unicode emoji。
- `EmotionEditorStyledText` 将原标记作为图片元数据保存，图片使用正文 fp 字号。SDK 返回的原生富文本是快照：只在图文表示变化时提交更新；普通键入不会重置内容，输入法预编辑期间不转换。提交后恢复原选区。
- 编辑图片沿用 `ImageResources.decodeImage`、下载/解码队列、磁盘缓存与取消信号。失败保留标记，冷却60秒；晚到且已不被当前正文引用的结果立即释放。为原生撤销保留至离页的工作集最多512张，包含在途容量检查；失败记录同样有界，饱和时整体退避，不清空冷却制造重试循环。
- 撤销/重做保留最多100次、20万 UTF-16 单位的纯文本历史。表情面板通过显式用户编辑入口记录历史；外部草稿恢复和发送清空重置历史。剪贴板使用本机纯文本，空或非文本粘贴不替换选区；异步复制/剪切/粘贴写回前核对组件、版本与选区。
- 阅读侧通知正文/引用摘要、私信气泡/会话摘要复用 `SocialRichText` 的纯表情模式，保留原容器导航、字体、省略与私信复制语义。
- 公共目录由 `SocialEmotionCatalog` 统一加载、持久化和刷新；阅读包含隐藏历史表情，选择面板过滤不可选项。目录公开请求复用安全重定向链且不解析或发送凭据，也不因账号切换取消。旧编辑目录缓存继续兼容。

## 受控原生入口

模拟器当前为未登录状态，发布入口进入官方登录页。因此新增仅属于 `ohosTest` 的独立 `EmotionEditorTestAbility` 与测试页面，挂载实际公共编辑器和阅读组件；使用固定公开表情字符串，不加载用户草稿或发送内容。正式主包不包含该入口。

安装签名测试 HAP 后运行：

```bash
hdc -t 127.0.0.1:5555 shell aa start -b com.example.weibo -m entry_test -a EmotionEditorTestAbility
```

页面提供四种输入布局、受控插入/撤销/重做以及普通文本粘贴探针。它验证公共组件的原生行为，不替代登录后的业务页面与真实接口验收。

## 验证证据与边界

本机产物位于 `test_data_20261211_emotion_completion/`，包含主/测试 HAP 构建日志、宿主与原生测试报告、原生层级和截图。旧版本的空白编辑器截图用于复现，不作为通过依据。

- 宿主纯逻辑回归64/64通过，覆盖目录、旧缓存、隐藏表情过滤、编辑辅助、UTF-16/图文映射、整枚删除、限长、选区与历史、有界失败退避。另有公共/私有重定向专项宿主测试通过；平台能力为桩。
- 原生受控页面验证实际文字/图片显示，插入→撤销→重做完整往返、原生中文输入法预编辑与候选提交、键入文字、跨表情选区替换、整枚退格与键盘撤销。
- 编辑器图文全选复制到普通 TextInput，得到完整原始标记；清空后粘回恢复图文。只读两张表情原生全选→复制→普通 TextInput 粘贴得到 `[千古玦尘][浪]`。
- 评论、转发及私信布局的五行受控样本保留完整正文，输入区域按四行预算滚动。

实际登录后的四页面草稿恢复、通知行导航、真实私信数据、账号切换全流程、真机、320vp/600vp/840vp完整边界、大字号与浅深色完整矩阵仍需补验。图片失败及超额退避由受控策略测试覆盖，未在真实网络断连下逐项验证。没有执行发布、评论、转发、私信发送或点赞等真实写操作。

### 收尾审查前的构建与原生回归

- 主 HAP：BUILD SUCCESSFUL，6s739ms；测试 HAP：BUILD SUCCESSFUL。使用工程现有 SDK、签名和 API 配置。
- 模拟器 `127.0.0.1:5555`，最终筛选七套原生 Hypium：`SocialTextParser,SocialRichTextCache,SocialEmotionCatalog,ComposeEditing,EmotionEditorDocument,EmotionEditorStyledText,P2DataSafety`。Tests run85 / Pass85 / Failure0 / Error0 / Ignore0，OHOS_REPORT_CODE0、TestFinished-ResultCode0；日志 `final-native-tests.log`。
- 最终测试包 SHA-256：`cf7bcbc33e9ceea7836c755ae361ceef9210ba0b8b9d367610974f2611497a26`。包含真实 StyledString/PixelMap 测试和公共跨会话重定向回归。
- 修复后图文与插入/历史：`harness-11-fixed-ready.png` 至 `harness-14-fixed-redo.png`；中文候选：`harness-17-ascii.png` 至 `harness-19-ime-committed.png`；普通文本复制/粘回：`harness-23-editor-probe-paste.png`、`harness-26-editor-pasted-back.png`；单图选区复制：`harness-43-single-editor-image-selected.png`、`harness-46-single-image-probe.png`。
- 原生空/纯图片剪贴板粘贴保护、断网恢复后的图片重新加载尚未独立操作验收；保护代码已审查，失败退避策略通过受控测试。最终主包已保留数据覆盖安装并启动，没有替用户登录。

### 收尾审查回归记录

历史预算与已有文字颜色同步补充后，原生88项首次运行87通过、1项失败，失败位于颜色测试的前置颜色差异断言；`native-color-before-fix.log` 保留原始失败证据。此轮不标记通过，后续结果以修复后的独立记录为准。

### 最终定位与通过结果

- 定向复验确认：测试模块生成的 `entry_test` 颜色资源 ID 在原生颜色接口解析失败，两个颜色均回退成不透明黑；测试窗口的 ResourceManager 按名称可读到实际主题颜色。测试改用资源管理器读取同一业务资源的 ARGB，再逐通道验证原始/目标/更新后的颜色，保留所有前置差异、图片、标记及行高断言，没有修改业务颜色。定向5/5通过，证据 `color-diagnostic-final-native.log`；原失败和诊断保留。
- 生产编辑器的原生转换统一在本组件 `UIContext.runScopedTask` 内运行，确保图片异步返回后的字体资源解析仍使用对应窗口。普通键入不提交无变化快照，预编辑期间仍延迟转换/重绘。
- 收尾后的宿主回归66/66通过。最终七套原生 Hypium **88/88通过**，Failure/Error/Ignore均0，OHOS_REPORT_CODE0、TestFinished-ResultCode0；日志 `final-native-tests.log`。
- 最终签名测试包 SHA-256：`cfe76165daab702a8297f195881a6db7e968afa1e6e40a231814fff2008fa486`。主 HAP BUILD SUCCESSFUL（5s367ms），测试 HAP BUILD SUCCESSFUL；主包 SHA-256：`3cae0e19609f0aec84700d0cda2b55393a4709378a2583412fb3f0a661c96a7c`，已保留数据安装并启动。
- 历史预算按撤销与重做两栈合计约束；超长输入仍可撤销，但超过预算的快照不保留为重做记录。已有文字颜色在实质资源色变化时同步，等价资源对象不会引发普通键入重置。
