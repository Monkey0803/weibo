# 表情 Grid 验证（2026-12-11）

## 实现与复用

- `ComposeAssistPanel` 仅表情模式改用原生 Grid / GridItem + Repeat 虚拟化；复用 ComposeAssistViewModel 分类过滤、目录缓存、服务端顺序、表情 ID 与插入回调。用户和话题仍使用 AppVirtualPagedList。
- 最小媒体槽位56vp，间距8vp，图片44vp等比居中。列数按真实内容宽度计算，资源读取先从px转换回vp；无图片的文字单元允许随内容增高，分类切换滚动至第一项。
- CachedNetworkImage 新增默认空的可选 `failureLabel`，仅表情传入名称，失败后使用槽内单行文字，不展示放不下的重试区。外层插入按钮保留完整读屏名称。检索 ImagePreviewItem、AnimatedNetworkImage、WeiboMediaTile 调用，均不设置新参数，保留原有失败与重试展示。
- 尺寸登记在 float.json 与 ui-size-exceptions.json，并同步 UI_SPEC。没有新增依赖、权限或网络请求链路。

## 构建、静态检查与评审

- 主工程 entry@default HAP：BUILD SUCCESSFUL，DevEco 内置 Node/JBR/Hvigor 与当前工程 SDK/签名，未改构建配置。日志保留本机 `test_data_20261211_emotion_grid/main-build.log`。
- UI 检查器自测、全量检查：通过，200个ArkTS文件、113个尺寸资源；`git diff --check` 通过。
- 独立代码评审先发现44vp图片失败提示溢出；以可选文字后备修复后复查，无遗留确定问题。
- 主机现有 ComposeEditing、ComposeSafety、ComposeMediaPolicy、AdaptiveLayoutMetrics 四套件32/32通过。装饰器与平台服务使用替身，不代表原生运行；本次无新增业务流程测试。

## 原生验收

原生验收在独立 Codex_EmotionGrid_1211 模拟器（HDC 127.0.0.1:15559）与隔离工程副本执行，未操作共享设备。使用真实 ComposeAssistPanel、ComposeAssistViewModel 和图片加载组件，通过受控目录与缓存提供确定样本；未登录、未发送业务写请求。面板、图片组件、尺寸资源已逐字节核对与主工程一致。

- 已完成30个唯一截图状态：320vp面板12组、360vp面板10组、600vp与840vp各4组。覆盖字号1/1.3/1.75、浅深色、图片和无图片的文字分类；不是所有尺寸的全组合。扣除面板边距后内容宽288/328/568/808vp，实际列数分别4/5/9/12。
- 6项原生交互均通过：首项图片插入、长网格滚动后插入第45项、短文字分类首项插入、切回长分类重置到第一项、用户插入、话题插入；回调内容分别为对应图片/文字标记、@用户和#话题#。
- 窄屏1.75倍字号下，中英文文字表情单元自然增高；图片失败使用单行省略文字，无内层重试按钮覆盖相邻格。正常图片通过有效64×64 PNG种入原ImageDiskStorage，再经真实ImageDisplayViewModel和CachedNetworkImage解码渲染。
- 截图/层级、矩阵与交互记录位于本机 `test_data_20261211_emotion_grid/`，索引为 `matrix_unique.json`、`matrix_observations.json`、`interaction_results.json`、`source_manifest.json`。
- 原生Hypium四套件32/32通过，Failure/Error/Ignore均0，OHOS_REPORT_CODE与TestFinished-ResultCode均0；日志为 `hypium-run-retry.log`。首次启动因隔离副本软链缺失Hypium模块而App died，未进入断言；仅在临时副本复制完整依赖并重建后复跑通过。专用模拟器已停止。

验证曾遇到隔离工程HAR路径、fixture命名/资源及Java环境问题，修正隔离环境后构建成功。一次UI层级读取超时重试恢复，超时本身不记通过；早期fixture图片文件无法解码，改用有效PNG后才记录正常图片通过。相同URL并发样本曾出现图片失败后备，未将此现象作为真实网络图片加载或性能通过的证明。

## 边界

受控面板内容宽度不能等同于各尺寸真实设备完整外壳验收；表情本次布局不改变原有编辑器插入、账号及服务端流程。真实登录、真实发布、真实表情目录网络加载、完整编辑页弹层/导航/编辑器生命周期、全英文应用语言、品牌色/照片背景全组合、实机材质与性能均未在本轮验收。未修改共享工程测试入口，保留工作区原有无关改动；本轮尚未提交或推送。
