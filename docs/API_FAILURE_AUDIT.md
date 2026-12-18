# 全接口失败处理与访问边界排查

日期：2026-12-11。范围为本仓库实际调用的接口，不代表微博所有对外 API。盘点覆盖 `WeiboRepository` 的29个公开异步入口、对应备用/补充请求、CSRF探测、上传和媒体请求路径。

## 排查口径

- 静态检查、受控响应测试、原生测试、真实读取及真实写入分别记录；不把登录态读取成功当作游客成功。
- 明确的空数组可以显示为空；拒绝响应、缺少约定列表、身份或统计字段不能默认成功、默认退出或默认归零。
- 真实检查只读取。通知列表和私信会话不做真实请求，避免改变已读状态；发布、评论、转发、点赞、关注、收藏变更、删除、上传及私信发送仅使用替代客户端验证，不触发线上操作。
- “需账号”下表指应用访问契约；公开内容并不保证接口允许裸匿名访问。游客原生读取与首次初始化的边界见本文真实只读检查记录。

## 全部业务入口清单

以下路径省略查询值。m 为 `m.weibo.cn`，www 为 `weibo.com`，api 为 `api.weibo.com`；没有把会话信息转发给任意输入 URL。

| 入口 | 实际请求/复用路径 | 访问与失败处理 |
| --- | --- | --- |
| session | m `/api/config` | 必须有明确布尔登录标记；登录还需有效UID。缺失/异常是解析失败，不能伪装未登录或接受对象UID。 |
| feed | 热门 m `/api/container/getIndex`，关注 m `/feed/friends` | 热门可尝试官网游客会话；关注需账号。明确数组为空与失败区分，分类保留独立游标。 |
| search | m `/api/container/getIndex`，综合/实时/热门/视频搜索参数 | 公开读取仍受平台会话限制；列表结构必须存在，不将未知响应当零结果。 |
| searchUsers | 同上，用户搜索参数 | 用户数组或卡片结构明确存在；不将漂移数据默认为无人。 |
| postDetail | m `/api/statuses/show`，按需 `/statuses/extend` | 主帖需ID。长文为可选补充，失败仍按原规则使用嵌入全文/原文并标记不可用。 |
| postInteractionSnapshot | 同详情请求，不展开全文 | 关键互动字段缺失不能用于确认未决写操作。 |
| comments | m `/comments/hotflow`，备用 `/api/comments/show` | 登录/限流/受限状态不继续备用请求；格式漂移时保留既有有界兼容路径。basic续页继续以原始页长度判断，无效实体过滤不截断后续页。 |
| profile | m `/api/container/getIndex`，可选 www `/ajax/profile/detail` | 主用户必须有ID；补充资料失败不清空已取得的主资料，不把补充缺失视作主请求失败。 |
| userPosts | m `/api/container/getIndex` 用户微博参数 | 显式列表/卡片结构；已有“确实没有公开内容”的窄文案兼容保留，认证/HTTP失败不套用为空。 |
| notifications | www `/ajax/message/cmt`、`/ajax/statuses/mentions`、`/ajax/comments/mentions`、`/ajax/message/attitudes`及like/likes备用 | 需账号。认证、限流、受限状态不被备用成功掩盖。提及次源网络失败可保留主源已知非空数据；无已知项时不宣称空结果。 |
| notificationUnreadCounts | m `/api/remind/unread` | 需账号。必须有合法非负数字统计；未知不显示0。失败保留缓存但不展示为当前有效计数。 |
| directMessageConversations | api `/webim/2/direct_messages/contacts.json` | 需账号；明确联系人数组，拒绝/未知结构不能成为空会话。 |
| directMessages | api `/webim/2/direct_messages/conversation.json` | 需账号；明确消息数组，身份/方向/游标按既有模型处理，不记录消息正文。 |
| sendDirectMessage | api `/webim/2/direct_messages/new.json` | 用户触发；需服务端有效消息回执，未知结果进入核实，不自动重发。 |
| like | m `/api/attitudes/create`、`/api/attitudes/destroy` | 用户触发；明确成功回执，未决结果保留写保护。 |
| createComment | 复用 createCommentDetail | 保留失败分类、认证、HTTP和等待信息，不将失败转成布尔成功。 |
| createCommentDetail | m `/api/comments/create` | 用户触发；必须有创建评论ID，未知结果需核实。 |
| commentReplies | m `/comments/hotFlowChild` | 读取仍受会话限制；明确数组/游标结构，保留已有缺失实体防护。 |
| hotTopics | www `/ajax/side/hotSearch` | 公开内容但匿名可用性受平台限制；必须有realtime数组。 |
| socialUsers | www `/ajax/friendships/friends`，粉丝使用同一路径的relate=fans参数 | 接口权限依目标和会话；必须有用户数组，分页保留原始页长度语义。 |
| reposts | m `/api/statuses/repostTimeline` | 有明确列表；仅已有精确“暂无转发”文案可转为空，登录/HTTP拒绝不转空。 |
| follow | www `/ajax/friendships/create`、`/ajax/friendships/destory` | 沿用服务器现有路径拼写；用户触发，需明确回执。 |
| favorites | www `/ajax/favorites/all_fav` | 仅当前账号；账号不匹配先失败，返回须为明确收藏数组；明确 deleted 标记保留不可操作占位，不因缺作者吞整页，未知结构仍失败。见[修复验证](FAVORITES_LOADING_VERIFICATION.md)。 |
| favorite | www `/ajax/statuses/createFavorites`、`/ajax/statuses/destoryFavorites` | 用户触发，明确回执；未知结果需核实。 |
| uploadPicture | m `/api/statuses/uploadPic`、picupload.weibo.com `/interface/pic_upload.php` | 账号发布流程使用；先解固定接口JSONP对象并做失败分类，再提取图片ID，不执行回调。PNG/GIF等按原准备流程，不新增上传重试。 |
| publish | m `/api/statuses/update` | 用户触发；必须有创建微博ID，不以本地内容冒充成功。 |
| deletePost | m `/profile/delMyblog` | 用户触发；服务端确认，未决结果需核实。 |
| repost | m `/api/statuses/repost` | 用户触发；服务端确认，不自动重发。 |
| verifyWrite | 按操作读取用户微博、评论、消息、资料或互动快照 | 只读核实；保留认证/限流/HTTP/等待信息。读取失败不能签发核实票据或清除未决写操作。 |

## 本轮修正与复用

1. 统一HTTP分类接受数值及数字字符串状态；非法flag返回解析失败。消息字段类型异常不会使拒绝重新变成成功。兼容认证错误21301/21327和限流10022/10023/10024；限流沿用 `RateLimitPolicy` 冷却。未知错误仍明确失败，不猜测成功。
2. JSONP提取收敛到 `WeiboJson.objectContent`，仅固定上传端点先处理包装；HTTP分类与发布仓库共用，不执行任何服务端脚本。
3. 微博/评论/用户/热搜/长文增加所需字段检查；明确空结果继续有效。会话复用 `WeiboJson.id` 处理UID类型。未读原有缺失字段保护保留，并补充原始attitudes与统计类型检查。
4. 评论候选与通知候选复用 `WeiboRepositoryContext.stopsReadFallback`，避免登录失效、冷却或401/403/429/432后继续尝试其他地址。候选接口切换与双来源聚合分别表达，不强行统一退化语义。
5. `verifyWrite` 各分支统一使用 `verificationFailure` 保留失败信息；未决保护及明确确认机制保留。
6. 通知新增 `unreadAvailable`，未取得可靠统计时复用已有无计数栏目资源、隐藏旧角标；真实零值才显示0。未读请求使用独立序号和账号校验，不受分类切换影响，迟到响应不能恢复旧计数。

标准错误码参考[公开错误码对照](https://www.cnblogs.com/lxwphp/p/9400049.html)，21301的处理另与本次读取的[官方网页脚本](https://h5.sinaimg.cn/m/weibo-lite/js/app.e5a067e2.js)一致；该历史对照不代表全部端点永久使用同一种响应格式。具体权限以服务器当次结果为准。

## 补充网络与调用方检查

- CSRF探测 `/api/config` 继续沿用既有Cookie策略；未取得新Token不会构造伪造Token或绕过服务器校验。
- 图片、动图及媒体保存通过 `SecureMediaTransport` / `MediaUrlPolicy` 处理，二进制内容不套用JSON空列表规则；每跳HTTPS及凭据范围检查、取消与容量上限保留。媒体失败不伪造下载成功。
- 检查首页、搜索/实体搜索、热搜、用户主页/资料、关注粉丝、收藏、转发、详情评论/回复、通知、私信与发布调用方；主列表均以 Result 成功且具有数据才进入EMPTY/READY，失败保持ERROR或分页失败。未读数的“默认0”显示已按上文修正。
- 用户资料与长文允许补充数据缺失；这类成功的范围限于已取得的主数据，不等同于所有可选接口成功。页面保留重试，分页失败不清空已有内容。

## 验证方式与未验边界

沿用已有并已注册的 `WeiboHttpResponse`、`WeiboParser`、`WeiboNotificationParser`、`WeiboRepositoryComposition` 和 `NotificationCenterViewModel` 套件。受控矩阵覆盖23个读取分支的认证/限流信息、缺失成功载荷、9个业务写入口的明确拒绝、两种上传格式、8类未决写的核实读取，以及会话、JSONP、真实零值与未读迟到响应。

第一轮完整原生回归541项中540通过、1个Error：新增basic评论全无ID即抛错与已有原始页续读用例冲突。已恢复该既有语义，未修改断言、删除或跳过测试；最终结果另以本轮复跑报告记录。构建曾遇系统Java shim不可用，使用DevEco自带JBR及进程级PATH、无daemon方式构建，没有变更工程SDK或签名。

本机证据目录为 `test_data_20261211_api_audit/`。真实写操作、通知/私信已读语义、无预存会话的纯游客环境及全部接口的真机/风控/权限组合不在已验范围；没有把静态审查或受控失败测试写成线上可用性通过。


### 最终原生业务回归

修正后完整原生 Hypium **542/542通过**，Failure/Error/Ignore均为0，报告码及ResultCode均为0。`hypium.txt`保留首轮541项中1个Error的失败证据，`hypium-final.txt`为修复后的完整报告；未使用ResultCode单独判断通过。业务写入始终为替代客户端，真实读检查结果与受控矩阵分别保存。


### 真实只读检查（当前原生未登录会话）

使用默认生产 `weiboRepository`，会话请求走真实 `/api/config` 及严格解析，返回 `loggedIn=false`，没有替代会话或业务写入。串行执行14项读取：11项成功、3项被服务器拒绝；未出现429/432，收藏因未登录跳过。成功结果的 `Result.ok.statusCode=0` 仅表示仓库未保留成功HTTP码，不记作已核实HTTP 200。

| 读取项 | 实际结果 | 数量/类别 |
| --- | --- | --- |
| 会话 | 成功，未登录 | loggedIn=false |
| 热门 | 成功 | 15 |
| 关注流 | 失败 | AUTH_EXPIRED，HTTP 200 |
| 综合搜索 | 成功 | 15 |
| 实时搜索 | 成功 | 10 |
| 用户搜索 | 成功 | 20 |
| 热点词 | 成功 | 52 |
| 公开详情 | 成功 | 1 |
| 评论 | 成功 | 11 |
| 楼中楼 | 成功 | 3 |
| 公开资料 | 成功 | 1 |
| 公开用户微博 | 成功 | 12 |
| 公开关注列表 | 失败 | API_REJECTED，HTTP 200 |
| 公开粉丝列表 | 失败 | API_REJECTED，HTTP 200 |

以上确认现有原生未登录会话可读取这一组公开内容，不代表清空Cookie后的首次游客初始化流程、所有用户/微博权限或全部端点可匿名使用。关注和关系接口的拒绝按错误呈现，没有强制转为空或绕过限制。证据 `smoke-results.json` 只保存操作名、成功/分类、状态和数量；会话项的count=0表示未登录，不是会话丢失。

### 通知原生视觉与恢复状态

受控真实通知页覆盖中文320vp/1.75字号/浅色、英文440vp/1字号/深色；各检查未知、确认零、7/8/9计数、失败后计数不可用，共8种布局断言。unknown使用无计数栏目，zero明确显示0；中文失效场景确认旧计数消失。**英文失效场景的最终截图只包含错误/重试区，没有完整栏目和入口，不能计作该场景稳定展示已通过**。其他应用成为前台后没有抢回设备补验；真实外壳角标与完整视觉矩阵未另外复验。

最终主HAP与恢复后的正式ohosTest HAP均构建成功，正式测试包经SHA256核对后后台安装；测试源码按字节恢复，没有启动应用覆盖用户当前前台。持久化语言/主题偏好未改；临时应用级中文/浅色/字号1配置没有抢前台执行cleanup，生产启动会重新加载原有语言/主题偏好，字号恢复未另行复验。非目标应用布局证据已删除。

本机汇总为 `validation-summary.json`，业务回归见 `hypium-final.txt`，逐接口读取见 `smoke-results.json`，布局断言见 `ui-results.json`。这些证据分别证明受控失败处理、当前会话读取及局部视觉范围，未把它们合并为“所有线上接口全部通过”。


### 提交范围与隔离快照检查

本次提交聚焦接口失败处理及未读计数，不包含此前尚未提交的超话展示、官方游客网页UI、其他图标迁移与布局调整。基于HEAD与暂存差异创建独立构建目录，主HAP、ohosTest HAP、UI检查器自测与静态检查均通过；542/542是完整工作区的原生回归记录，未作为独立提交快照的重复设备运行结果。

## 2026-12-16 游客复测

宿主机无 Cookie 请求热搜返回 HTTP 403，热门和关注返回 HTTP 432。手机模拟器经应用内官方游客页面建立会话后，原生热门、详情评论和回复列表可见。两种请求环境不同，登录态接口仍未验证。见[优化验收](OPTIMIZATION_QA.md)。
