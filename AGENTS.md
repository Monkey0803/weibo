# 微澜仓库开发约定

## UI 开发必须遵循视觉规范

本规则覆盖本仓库新增、修改及重构的页面和公共 UI 组件。

1. 开始 UI 工作前，必须阅读 `docs/UI_SPEC.md`，并检查以下现有实现，不能只依赖对话中的历史描述：
   - `entry/src/main/resources/base/element/float.json`：尺寸资源唯一真值。
   - `entry/src/main/ets/common/styles/AppVisualStyles.ets`：文字、卡片角色。
   - `entry/src/main/ets/common/components/AppUnreadBadge.ets`：共享未读角标。
   - 涉及固定壳层或大字体布局时，阅读 `AppTypographyMetrics.ets`。
2. 优先复用已有组件和用途明确的尺寸资源。布局/图标使用 vp，字号/文字行高使用 fp；文字字号和行高成对设置。不得硬编码非零尺寸，或借用无关用途资源凑数值。
3. 页面左右边距只由一层容器负责；文字容器优先最小高度，保留字号缩放、安全区及 600/840vp 响应式断点。
4. 新组件无法使用现有规则时，先判断是否应扩充公共组件或语义资源。确有平台/媒体特殊尺寸时，在 `docs/ui-size-exceptions.json` 登记具体用途，同时更新规范；不得为绕过检查批量添加例外。
5. 修改 UI、尺寸资源、例外登记或检查工具后，交付前必须执行并通过：

   ```bash
   node scripts/check-ui-spec.mjs --self-test
   node scripts/check-ui-spec.mjs
   ```

6. 静态检查不能代替视觉验收。布局改动应按影响范围检查窄屏、默认及大字体、浅深色、长文案；角标改动检查 `1/9/10/99/99+`，保存真实原生截图，并在 `docs/UI_ACCEPTANCE.md` 记录结果及未验项目。影响页面或公共组件时，完成相应构建和相关测试。
7. 不得通过删除检查、降低检查规则或改变业务数据来使检查通过。确需调整规范时，同步更新资源、组件、文档和验证记录，并说明原因。

## Git 与工作区

保留与当前需求无关的工作区改动。没有用户明确要求时不提交、不推送；提交操作继续遵循用户提供的全局 Git 提交约定。
