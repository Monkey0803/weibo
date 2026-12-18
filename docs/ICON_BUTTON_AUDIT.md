# 同类图标按钮排查

日期：2026-12-11。排查当前工作区自绘 Button，不修改业务流程。

## 本轮修正

首页初次错误区的登录与重试统一为透明背景、主题色轮廓、44vp 点击区域；删除上一轮新增且没有其他调用方的 primary 参数与配套前景色资源。保留两个图标、无障碍标签和原有事件。玻璃按钮继续沿用已有样式。

## 已统一的位置

共 29 处，涉及 16 个文件：独立重试 24 处，独立登录 3 处，按登录状态切换的按钮 2 处。已统一复用 AppIconButton，分别选择 LOGIN / REFRESH，保留原回调、禁用条件及完整读屏标签；原全宽按钮改由全宽居中 Row 承载 44vp 图标按钮。独立代码审查逐项确认 29 处回调、参数和条件对应，原生结果见 [统一替换验证](ERROR_ICON_ACTIONS_VERIFICATION.md)。下表逐项列出入口，链接指向所属源码文件。

| 位置 | 类型 |
| --- | --- |
| [AppVideoPlayer.ets](../entry/src/main/ets/common/components/AppVideoPlayer.ets) | 重试 |
| [ProfileContent.ets](../entry/src/main/ets/views/ProfileContent.ets) | 重试 |
| [ProfileContent.ets](../entry/src/main/ets/views/ProfileContent.ets) | 重试 |
| [ProfileTabView.ets](../entry/src/main/ets/views/ProfileTabView.ets) | 重试 |
| [ProfileTabView.ets](../entry/src/main/ets/views/ProfileTabView.ets) | 登录 |
| [ProfileTabView.ets](../entry/src/main/ets/views/ProfileTabView.ets) | 重试 |
| [DetailPageView.ets](../entry/src/main/ets/views/DetailPageView.ets) | 登录/重试（按状态切换） |
| [DetailPageView.ets](../entry/src/main/ets/views/DetailPageView.ets) | 重试 |
| [EntitySearchPageView.ets](../entry/src/main/ets/views/EntitySearchPageView.ets) | 重试 |
| [EntitySearchPageView.ets](../entry/src/main/ets/views/EntitySearchPageView.ets) | 重试 |
| [RepostListPageView.ets](../entry/src/main/ets/views/RepostListPageView.ets) | 重试 |
| [RepostListPageView.ets](../entry/src/main/ets/views/RepostListPageView.ets) | 重试 |
| [HomeFeedListView.ets](../entry/src/main/ets/views/HomeFeedListView.ets) | 登录 |
| [HomeFeedListView.ets](../entry/src/main/ets/views/HomeFeedListView.ets) | 重试 |
| [NotificationCenterPageView.ets](../entry/src/main/ets/views/NotificationCenterPageView.ets) | 重试 |
| [NotificationCenterPageView.ets](../entry/src/main/ets/views/NotificationCenterPageView.ets) | 重试 |
| [SearchTabView.ets](../entry/src/main/ets/views/SearchTabView.ets) | 重试 |
| [SearchTabView.ets](../entry/src/main/ets/views/SearchTabView.ets) | 重试 |
| [DirectMessageThreadPageView.ets](../entry/src/main/ets/views/DirectMessageThreadPageView.ets) | 重试 |
| [HotSearchPageView.ets](../entry/src/main/ets/views/HotSearchPageView.ets) | 重试 |
| [ProfilePageView.ets](../entry/src/main/ets/views/ProfilePageView.ets) | 重试 |
| [FavoritesPageView.ets](../entry/src/main/ets/views/FavoritesPageView.ets) | 登录 |
| [FavoritesPageView.ets](../entry/src/main/ets/views/FavoritesPageView.ets) | 重试 |
| [FavoritesPageView.ets](../entry/src/main/ets/views/FavoritesPageView.ets) | 重试 |
| [CommentRepliesView.ets](../entry/src/main/ets/views/CommentRepliesView.ets) | 登录/重试（按状态切换） |
| [DirectMessageListPageView.ets](../entry/src/main/ets/views/DirectMessageListPageView.ets) | 重试 |
| [DirectMessageListPageView.ets](../entry/src/main/ets/views/DirectMessageListPageView.ets) | 重试 |
| [SocialListPageView.ets](../entry/src/main/ets/views/SocialListPageView.ets) | 重试 |
| [SocialListPageView.ets](../entry/src/main/ets/views/SocialListPageView.ets) | 重试 |

## 保留文字的操作

发布、退出/确认、游客浏览、查看全部回复、加载较早消息、补载缺口以及带具体话题的继续搜索承载不同含义，不能统一使用刷新图标。菜单项和提示条操作保持现有文字及图标插槽约定，不将平台接口强改为纯图标。
