# 视频生命周期竞态证据

结果与环境见[验收报告](../../VIDEO_LIFECYCLE_RACE_ACCEPTANCE.md)。

- `candidate.json`：安装的主包/测试包及源码摘要。
- `red-summary.txt` / `green-summary.txt`：未修复的单项失败与修复后的完整回归。
- `*-nodes.json`：原生 UI 状态投影；URL 与系统窗口已省略。
- `*-instances.json`：仅本应用、含实例地址的 PlayerServer 条目；监控汇总另列。
- `loading-*` / `switch-*` / `rapid-*`：原生事件及设备端输入时间。
- `cleanup.json`：网络模拟与采集清理结果。

截图保留原始全屏内容，未编辑画面；未导出控制中心、账号页或带签名查询的 URL。没有用后台采集的空输出作为零实例证明。
