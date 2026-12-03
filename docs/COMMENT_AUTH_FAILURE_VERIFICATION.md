# 评论首屏登录失效反馈修复与验证

日期：2026-12-03。验证对象为当前完整工作区，包含本次修复与原有未提交 UI 改动；不是隔离的提交快照。

## 行为与复用

`DetailViewModel` 保留评论首屏的完整失败 Result，保留原 Repository 注入、请求序号和会话代次校验；刷新、页面失效、新帖子加载清理旧失败，迟到响应不覆盖当前状态。`DetailPageView` 复用 `FailurePresentation.message` 与现有字符串资源，三类登录信号（authRequired、NO_COOKIE、AUTH_EXPIRED）统一显示登录失效提示与“登录 / Sign in”按钮，其他失败保留具体原因和重试。

`FailurePresentation.requiresLogin` 将原 message/show 中完全相同的判断收敛到一份实现。已检查发布、私信、帖子卡片、个人资料及评论发送调用方，原 show 行为保持一致。回复弹层已有独立登录动作，本次没有另建提示或导航体系。

登录动作推入原共享栈的 PAGE_LOGIN，捕获当前帖子 ID。`LoginPageView` 在确认登录成功后 `pop(new Object())`，通知来源页重新读取一次评论；详情已离开或帖子已变化时不刷新。本机 SDK `navigation.d.ts` 明确 onPop 仅在传入 result 时触发，因此取消登录仍是普通返回，保留失效状态。初次 UI 验证暴露无 result 不触发回调后已修复，失败记录保留在本机 `ui-first-attempt.log`，不计为通过。

## 回归与构建

新增7项回归进入已有注册的 DetailViewModel 套件（List.test.ets 原本已注册）：登录三信号、普通网络错误及限流映射、重试中清理/成功为空、旧错误晚于刷新成功、新帖子清理、账号代次变化、页面离开失效。复用 TestResultQueue 和最小 DetailRepository，不访问真实网络。

最终完整原生 Hypium：513/513，Failure 0、Error 0、Ignore 0；OHOS_REPORT_CODE 和 TestFinished-ResultCode 均为0。主应用包、原始原生测试包与隔离原生 UI 夹具包均 BUILD SUCCESSFUL。UI 检查器自测及全量检查通过（185个ArkTS文件、111个尺寸资源）；git diff --check 通过。代码评审已复查成功返回协议，无未处理发现。

## 原生交互与视觉

专用模拟器 Codex_Weibo_VideoQA6（HDC 127.0.0.1:10031），1320×2232截图；440vp/1倍中文浅色及英文深色，320vp内容宽/1.75倍中文深色。320vp通过密度与内容宽度约束模拟，不代表真实窄屏设备验收。原生夹具只在独立副本通过 @Param 注入受控 Repository，复用产品 DetailPageView、LoginPageView 及原控件，没有改写产品事件。

| 场景 | 结果与证据 |
| --- | --- |
| authRequired、NO_COOKIE、仅 AUTH_EXPIRED | 均显示统一失效提示和登录动作；不再出现接口变化误导。见[中文浅色](qa/2026-12-03-comment-auth/auth-zh-440.jpeg)及[窄屏大字号](qa/2026-12-03-comment-auth/expiredkind-zh-320.jpeg) |
| 英文深色 | 提示自然换行，Sign in 可见。见[英文截图](qa/2026-12-03-comment-auth/auth-en-440.jpeg) |
| 普通首屏失败 | 显示受控错误“评论网络测试失败”，仍为重试，点击后停留评论页面。见[普通错误](qa/2026-12-03-comment-auth/error-zh-440.jpeg) |
| 登录入口 | 点击产品“登录”按钮进入真实 LoginPageView，原生树确认 PAGE_LOGIN 对应目标标记与 Web 节点存在，没有输入账号或密码 |
| 取消登录 | 系统 Back 返回详情，保留登录错误与入口，没有伪造登录成功 |
| 完成结果返回 | 夹具额外 QA 按钮调用与产品成功分支相同的 pop(new Object())，验证来源回调→重新读取→空结果，失效提示消失。见[恢复截图](qa/2026-12-03-comment-auth/returned-comments-refreshed.jpeg) |

本机完整日志、原生树与复现脚本在 `test_data_20261203_comment_auth/`；`reports/task-only.patch` 按任务开始前备份生成，排除 DetailPageView 的既有改动。测试结束恢复工作区常规主包及测试包，删除独立副本中的本机签名配置。

## 未验边界

所有评论返回数据为受控结果，没有执行真实微博登录成功、评论网络读取或写入；完成结果返回测试证明导航通知和评论刷新链路，不证明官方登录接口或服务端会话恢复。本次未覆盖真实设备、600/840vp边界、1.3倍字体和完整主题/背景矩阵；未以本次局部原生验证宣称其他页面视觉通过。原工作区无关修改保留，提交仅纳入本次修复、回归与验收证据。


## 精确提交快照复核

按任务开始前备份从混合工作区提取修复，只保留 DetailPageView 的错误提示及导航增量，UI_ACCEPTANCE 只纳入本节记录。独立 HEAD 快照加这些增量：主包、测试包构建通过，Hypium 507/507、Failure 0、Error 0、Ignore 0、两个结束码均0；UI检查器自测和全量检查通过（184个ArkTS文件、111个尺寸资源）。与上文完整工作区513项的差异为排除其他未提交修改新增的6项测试，不代表删除回归。摘要见[提交快照验证](qa/2026-12-03-comment-auth/validation.txt)。本次没有重跑真实登录或接口验收。
