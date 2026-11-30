# 私信能力增量接入报告

## 变更范围

- 新增私信模型、请求策略和多形态响应解析器。
- 在现有 Repository 与 HTTP 客户端中追加 `api.weibo.com` 的会话列表、详情和文本发送链路。
- 新增会话列表及会话详情 ViewModel，按账户隔离异步结果。
- 从通知中心进入私信列表，再进入会话详情；输入框仅在用户点击后获取焦点。
- 新增中英文资源和请求策略、解析器 Hypium 用例。

## 安全与失败诊断

- 日志只记录 endpoint、HTTP 状态、响应字节数与结构指纹，不记录 Cookie、私信正文或联系人信息。
- 发送只有在服务端返回可解析的消息对象后才视为成功；失败时保留输入内容。
- 不在本地持久化私信内容。

## 构建对比

- 接入前：主 HAP 构建成功，0 个 ArkTS ERROR。
- 接入后：主 HAP 与 ohosTest HAP 均构建成功，0 个新增 ArkTS ERROR。
- Mate 70 Pro 真机 ohosTest：142/142 通过，0 失败、0 错误。
- 既有 ArkTS 警告保持存在，本次未扩大范围处理。

## 回滚

- 删除新增 DirectMessage 模型、策略、解析器、ViewModel、View 与测试文件。
- 撤销 RouterConstants、ScrollerRegistry、Index、NotificationCenterPageView、AuthViewModel、WeiboSession、WeiboHttpClient、WeiboRepository、资源文件和测试聚合器中的追加项。

## 未验证项

- 2026-11-30 已在 HUAWEI Mate 70 Pro（OpenHarmony 7.0.0.111）完成真实账号只读验收：会话列表、摘要、本地化时间、下拉刷新和会话详情均正常；输入框不自动聚焦，空输入发送按钮禁用；contacts/conversation 请求均为 HTTP 200，未出现解析漂移诊断。
- 向真实联系人发送私信属于外部写操作；没有明确测试对象前不执行发送验收。
