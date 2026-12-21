# 微澜

一个使用 ArkTS、ArkUI 和 HarmonyOS Design System 构建的第三方微博客户端实验项目。“微澜”为独立应用名称，不代表微博官方产品。

当前工作区的能力、实现入口与验收边界统一见 [当前实现与验收索引](docs/CURRENT_STATUS.md)。以下为能力摘要，代码实现不表示真实接口和真机验收全部通过。

## 当前能力

- 内置微博移动网页登录，并同步 ArkWeb Cookie 到原生网络请求
- 热门微博、关键词搜索、个人主页与用户微博
- 微博详情、图片、视频和评论浏览
- 纯文本、纯图片及最多 9 张图片的微博发布
- 深浅色主题、响应式布局及 HarmonyOS 沉浸光感适配
- 脱敏网络诊断日志和分类错误处理

微博移动网页接口并非稳定的开放 API，关注信息流、详情补充和写操作可能因服务端策略变化而不可用。

## 开发环境

- DevEco Studio
- HarmonyOS SDK 26
- 最低兼容 API 23

克隆项目后，请在 DevEco Studio 中配置自己的调试签名。工程不会提交证书、密钥或签名密码。机器签名保存在 Git 忽略的 `build-profile.local.json`，由 Hvigor 在内存中加载；配置结构与构建方式见 [AGENT.md](AGENT.md#构建--运行)。

## 构建

```bash
hvigorw --mode module -p module=entry@default -p product=default assembleHap
```

当前实现与验收状态见 [docs/CURRENT_STATUS.md](docs/CURRENT_STATUS.md)；[docs/PRD.md](docs/PRD.md) 和 [docs/TECH_DESIGN.md](docs/TECH_DESIGN.md) 保留历史首版产品与技术规划。

## 本地签名

在应用根目录运行 `bash ../HAR/init.sh weibo`，加 `--build` 可编译。只提交无签名的 `build-profile.example.json5`。根 `build-profile.json5` 与可选的 `build-profile.local.json` 仅供本机使用。配置格式与迁移步骤见 [HAR 本地签名](https://github.com/Monkey0803/HAR#本地签名)。
