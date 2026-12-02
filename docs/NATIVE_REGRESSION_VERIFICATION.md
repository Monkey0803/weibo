# 完整原生回归与 TestAbility 生命周期修复

日期：2026-12-02。基线 `e01a356`，以隔离副本验证，仅叠加测试入口修复及新增测试；不混入其他工作区源码/测试改动。

## 根因与对照

基线锁屏运行的系统日志顺序为：

1. `Foreground: failed: screen is locked`，测试窗口没有 ShowWhenLocked 标志。
2. `window show failed, retCode: 14` → `OnSessionException` → `TerminateAbility:TestAbility`。
3. 原 `onDestroy()` 调用 `finishTest(..., -2)`，完整报告缺失。

测试原先从 `onCreate()` 就开始执行，早于窗口能否显示的确认。短套件可能在窗口失败前结束，较长用例则被中断；只增加 Hypium timeout / aa wait 或唤醒屏幕不能保证设备已解锁。此前中断时恰好在五秒等待或图片解码处，不足以说明这些用例有缺陷。

保持同一基线 HAP、未修改测试，用原生输入解锁无密码的专用模拟器后，完整 **442/442** 通过。这证明本轮复现由锁屏下窗口前台显示失败触发，而非五秒等待用例失败。不能据此追溯断言每一份旧截断日志的系统原因；旧结果仍按原快照保留。

## 修复与回归覆盖

- `TestAbility` 等内容加载、窗口保活准备和真实 `WindowStageEventType.SHOWN` 都完成后，才领取一次 Hypium 执行权；不再在 `onCreate` 提前运行。
- 启动等待有 15 秒上限；加载/窗口准备失败、窗口销毁或 Ability 销毁仍明确失败，提示先解锁设备。不会自动解锁、申请锁屏显示权限、删除失败检查或伪造成功。
- 原生测试窗口独占屏幕保活设置，退出时解除。每个 WindowStage 使用独立租约；迟到 content 回调不能访问旧窗口，销毁期间尚未完成的保活初始化会对捕获窗口再次撤销，不影响新窗口。
- 监听器、启动定时器及窗口租约由 TestAbility 成对清理。应用生产源码、权限、SDK、签名配置及播放/账号行为不变。
- 新增并注册 `NativeTestRunGate` 套件 12 项：就绪次序、只启动一次、隐藏/销毁/超时后的迟到事件、重复失败抑制，以及迟到 content、启用保活期间销毁、新窗口隔离和准备失败清理。主机 12/12，通过只读评审。

## 实际运行结果

环境：API 26 手机模拟器 `Codex_Weibo_VideoQA6`；运行期间通过所属 PID 5994 核对 HDC 目标 `127.0.0.1:5555`。测试包使用工程已有 SDK、依赖和本机签名。

| 候选与条件 | 实际结果 |
| --- | --- |
| 基线主 HAP / ohosTest HAP | BUILD SUCCESSFUL |
| 基线、锁屏 | 原错误复现：ResultCode -2，无完整报告 |
| 同一基线、解锁 | Tests run 442，Pass 442，Failure/Error/Ignore 均 0，ResultCode 0 |
| 最终修复测试 HAP | BUILD SUCCESSFUL |
| 最终修复、锁屏负向 | ResultCode -2；明确窗口未就绪/解锁提示，`shown=false started=false`，没有执行用例，也没有成功报告 |
| 最终修复、解锁完整回归 1 | **454/454**，Failure 0、Error 0、Ignore 0；ResultCode 0；taskconsuming 8634ms |
| 相同最终包、解锁完整复跑 2 | **454/454**，Failure 0、Error 0、Ignore 0；ResultCode 0；taskconsuming 9463ms |

两轮完整执行均使用原 `List.test.ets` 全部默认注册，只新增 12 项；没有 class/notClass 过滤、跳过、缩短五秒等待或改变断言。原生图片解码用例也已通过。真实接口写验证沿用既有显式启用条件，本次没有开启；完整回归表示默认本地测试套件，不代表真实服务端功能验收。

## 运行与证据

运行前确认目标设备已解锁且允许测试窗口正常显示；`power-shell wakeup` 仅唤醒，不能替代解锁。不得为运行测试改动设备安全设置。启动后必须核对 `Tests run / Pass / Failure / Error / Ignore`、`OHOS_REPORT_CODE` 和 `TestFinished-ResultCode`；hdc 命令退出为 0 不能单独证明通过。

本次命令为 `aa test -b com.example.weibo -m entry_test -s unittest OpenHarmonyTestRunner -s timeout 60000 -w 120000`，通过已核实的 HDC 目标执行。构建、锁屏负向和两次完整结果分别保存在本机 `test_data_20261202_native_regression/`；`validation_summary.json` 记录最终测试 HAP SHA-256。原始系统日志仅保留本机，不纳入提交。

本次关闭了此前[播放器](VIDEO_PLAYER_GOVERNANCE_VERIFICATION.md)、[Repository](REPOSITORY_GOVERNANCE_VERIFICATION.md)、[账号/外壳](AUTH_SHELL_GOVERNANCE_VERIFICATION.md)记录中的完整原生入口未验项；各文档的真实网络、原生播放器交互、多账号及视觉/真机未验边界仍然有效。
