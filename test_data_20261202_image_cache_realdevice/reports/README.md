# 图片缓存真机验收（2026-12-02）

原始截图、UI树、构建日志和HAP在本机同目录保留，未纳入源码提交；文中截图名称用于本地核对。

设备为 HUAWEI PLR-AL00 真机，API 26，屏幕 1316×2832。仅使用指定目标 10.155.89.11:45679。设备公开属性与应用版本见 [inventory.json](inventory.json)。生产签名 HAP SHA256：`e353d55e7f1e0f59c88e47626a1e8af05fa2eafd4620c8316c4d846a944d358d`，普通覆盖安装成功，见 [install-production.txt](install-production.txt)。未卸载、清数据或更改签名/权限，原账号、橙色主题、图片背景和字体设置保留。

## 真实公开帖子与 CDN 图片

- 热门公开帖「啵神爱摩托」九图：3×3 全部可见；网格 bounds `[94,888][1222,1912]`，九个 cell 各约 368×333 px。见 nine-grid.jpeg（本机 `../screenshots/nine-grid.jpeg`） 及同名 JSON。
- 点第九张：显示正确照片及 `9 / 9`，见 nine-open9.jpeg（本机 `../screenshots/nine-open9.jpeg`）。连续 `9→8→7→8→9`，索引和图片都正确，见 `swipe9to8`、`swipe8to7`、`swipe7to8`、`swipe8to9` 同名截图/层级。
- 第九张双击放大、水平拖动优先移动图片，复位后横滑进入第八张。见 `zoom9`、`zoom-pan9`、`zoom-reset9`、`zoom-reset-swipe8`。后两帧工具栏因自动隐藏未显示索引，使用实际照片内容确认第八张。返回后九图 bounds 不变，滚动位置保留，见 `return-feed`。
- 仅搜索一次公开关键词 `GIF`。公开帖 blacksodadrink24「盘点那些神级gif」九图第 1 张持续播放通过：5 帧跨 27.47 秒，图像内 ROI 每次都有显著像素变化，见 `public-gif2-open`、`public-gif2-t0..t3`。
- GIF2 退出预览后重进、Home 后台后回到应用，都继续变化。见 `gif2-reenter`/`gif2-reenter-t1` 与 `gif2-resume`/`gif2-resume-t1`。后台期间未截图外部应用。
- 帧比较 ROI 排除系统栏、时钟与应用工具栏；每帧原始截图、UI 树保留。数值、范围和采集时间见 [gif-frame-comparison.json](gif-frame-comparison.json)。这里以文件采集时间近似采样间隔，不作为端到端性能指标。

## 发现与未确定项

1. 公开帖 yumama_pepe（11月29日，正文「饭制gif cr amai427」）显示动图格式标识，但预览内图片在 5 次采样、约 49.76 秒内完全静止；重新进入仍静止，菜单无高清入口。见 `public-gif-open`/`public-gif-t0..t3`、`gif1-reenter`、`gif1-menu`。尚未检查源文件实际帧数、CDN 档位，因此不能把该现象直接归类为播放引擎故障。另一个真实 GIF 持续播放已经通过。
2. 动图 badge 为长文「检测到动图格式（GIF / WebP）」，在九图小格上占两行，遮挡较多图片；已向实现代理报告，尚未修复复测。
3. 本轮未改变网络状态、缓存设置或账号，未执行离线/清理/保存/分享动作；不能据本轮截图声称零请求、本地缓存命中或保存分享成功。

本轮只读浏览真实公开帖子，无点赞、评论、关注、发布、收藏、相册保存、分享或剪贴板写入。未安装测试夹具；模拟器证据与此前缓存逻辑测试另见 `test_data_20261202_image_cache`，不作为本轮真机证据。

## 数值诊断构建复现（同日）

诊断 HAP SHA256 `c4b4cc261dbf5919223a68144dd9dfa808913f1f6ba4807c7f108d806bfee909`，覆盖安装成功，未清缓存。安装记录见 [install-diagnostic.txt](install-diagnostic.txt)。只采集 `ImageAnimation` DEBUG tag，未修改系统日志级别，也未采集网络或凭据日志。

- 首舞台 GIF 文件有动画头、7,945,827字节、27帧，确非静态 payload。预览请求预算25,165,824字节，计算解码结果25,195,212字节，单资源已超预算29,388字节，且当时已有23,068,800字节动画仍持有。见 [diagnostic-stage-log.txt](diagnostic-stage-log.txt)。打开与后续帧 ROI 差异0。
- 再返回列表并打开此前正常的 GIF2，22帧/1,659,587字节，预览解码20,275,200字节，已有23,068,800字节仍持有；此轮也静止，`diagnostic-good-open/t1/t2` ROI差异0。见 [diagnostic-good-log.txt](diagnostic-good-log.txt)。这不推翻上一构建真实27秒连续播放，但证明页面转换后的全局动画预算竞争可导致可见预览退化。
- 结合只读源码，`desiredSize` 使用 Math.round，解码后以全局24MiB拒收超额结果。实现代理已接到复现结果；修复和新构建复测尚待完成。
- 短 badge「动图」已在列表与九格确认，见 `diagnostic-results`，原两行长文问题已修正。

## 修复后最终真机复测

修复 HAP SHA256 `c634ade24c10b1ecfc8cf0e5f4b2743de56a762fa8fb987cc71563553ee9cbaa`，普通覆盖安装成功，见 [install-fixed.txt](install-fixed.txt)。仍未清缓存、改账号/主题/字体/权限，未安装夹具。以下证据来自真实公开帖子及生产组件。

- **原静止舞台 GIF 已恢复**：`fixed-stage-open/t0/t1/t2/t3` 5帧跨18.52秒，图片ROI出现明显变化。中间t1/t2采到同一循环帧，后续t3继续变化，不将重复采样判作停止。27帧，进入预览前 held=0，解码25,090,560字节，低于24MiB（25,165,824）。见 [fixed-stage-log.txt](fixed-stage-log.txt)。
- **GIF2 持续播放**：`fixed-good-open/t0/t1/t2/t3` 跨19.30秒，每相邻段图像均变化。22帧，preview held=0，解码20,275,200字节，见 [fixed-good-log.txt](fixed-good-log.txt)。
- **两张 GIF 生命周期均通过**：分别退出预览重进及Home后台再返回，原图继续动画；各两帧ROI均有明显变化，见 `fixed-stage-reenter(-t1)`、`fixed-stage-resume(-t1)`、`fixed-good-reenter(-t1)`、`fixed-good-resume(-t1)`。
- 原始帧时间和排除工具栏/状态栏的ROI差异见 [fixed-gif-frame-comparison.json](fixed-gif-frame-comparison.json)。未据此推算帧率或流量性能。
- **最终九图/切图回归通过**：公开帖 blacksodadrink24 3×3九个GIF格全部显示，网格 `[94,970][1222,1994]`，见 fixed-nine-grid.jpeg（本机 `../screenshots/fixed-nine-grid.jpeg`）。点第九格显示9/9；连续9→8→7→8→9，各索引正确并显示对应图像；双击放大、水平拖动仍9/9、复位后横滑8/9，见 `fixed-nine-open9`、`fixed-swipe*`、`fixed-zoom*`。返回列表网格bounds不变，见 `fixed-final-return`。
- 短 badge「动图」正常一行显示。此前报告的预算与长badge问题在本次构建均已复测修正；本轮没有发现新的阻断问题。

完成后保留在自己的GIF搜索结果页。未操作外部应用，后台期间没有截图外部页面，没有社交写操作。本次结论限于上述真机及图片集；缓存命中零请求、弱网流量和内存/卡顿性能不由本轮截图证明。

## 最终提交候选包与限定原生测试

最终生产包 SHA256 `d0c1e96cf05aebfb1a9d1525940b519ec0052b33fd8509c97d92173097cd25a6`，普通覆盖安装成功，见 [install-final.txt](install-final.txt)。在此准确版本重验：舞台GIF打开→关闭→重新打开，后续4次非均匀采样跨13.65秒，图像ROI每段都有变化；GIF2采样跨17.17秒，每段亦变化。见 [final-gif-frame-comparison.json](final-gif-frame-comparison.json)。九格全部可见（`final-nine-grid-clean`），点击9显示9/9，9→8→9，双击放大、平移仍9/9、复位右滑8/9均通过（`final-nine-open9`、`final-swipe*`、`final-zoom*`、`final-reset-swipe8`）。采样间偶发系统通知横幅的4组画面已排除，使用无横幅证据，不包含通知内容。

最终测试HAP SHA256 `befc154bf0a89d42c0ff86299644bc76c5eb206cb7fe8f6e2ef57b32c3018298`，仅覆盖测试模块。严格使用六个图片类过滤器，没有运行其余账号/网络写操作测试：

```sh
hdc -t 10.155.89.11:45679 shell aa test -b com.example.weibo -m entry_test -s unittest OpenHarmonyTestRunner -s class ImageFileCache,ImageDiskStorage,ImageQualityPolicy,ImageWorkQueue,AnimatedFrameBudget,AnimatedPreviewSession -s timeout 15000 -w 60000
```

**原生真机25/25通过，Failure0 / Error0 / Ignore0，REPORT_CODE0**。六类数量为12、1、3、2、4、3；见 [native-image-tests-final.txt](native-image-tests-final.txt)。测试后的force-stop/重新启动是普通EntryAbility，非夹具；「我的」仍显示管理账户/退出登录，原橙色选中、图片背景保留（`final-account-check`），真实舞台GIF重新打开持续变化（`final-posttest-gif`、`final-posttest-gif-t1`）。未操作退出登录、管理账户按钮或更改任何偏好，未清数据，测试后停在自己应用的图片预览。
