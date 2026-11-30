# 私信能力接入前盘点

- 日期：2026-11-30
- 模式：Brownfield 增量接入
- 目标：私信会话列表、会话详情与文本发送
- 工程：单 `entry` HAP，`bundleName=com.example.weibo`，设备为 phone/tablet
- SDK：target 26.0.0，compatible 6.1.0(23)，HarmonyOS runtime
- 状态管理：主页面与 ViewModel 使用 V2；本次沿用现有 `model/service/viewmodel/views` 分层
- 导航：单 `NavPathStack` + HDS Navigation；本次仅追加两个页面映射
- 资源：`base`、`zh_CN`
- 测试：Hypium ohosTest 已配置
- 签名：现有 debug signingConfig 保持不变
- 接口现状：工程内此前没有私信模型、请求策略、解析器或页面
- 接入前基线：`assembleHap` 成功，0 个 ArkTS ERROR；工作区存在与本功能无关的既有暂存和未暂存改动，均保留

## 兼容与降级

- 私信依赖微博网页 `webim/2/direct_messages` 接口，不是稳定公开 API。
- 返回结构未知或变更时不猜测内容，统一进入结构漂移诊断并展示明确失败态。
- 账户切换、退出或登录失效时清空私信列表状态，避免跨账户显示旧数据。
