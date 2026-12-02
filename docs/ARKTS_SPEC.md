# 微澜 ArkTS 语法规范

本文件是 `.ets` 源码（含测试）的强制语法与组件约束，修改前必须阅读。通用开发规则及专项阅读入口见 [AGENTS.md](../AGENTS.md#文档职责与阅读入口)，SDK、签名、权限、工程配置及入口不变量见 [ArkTS 与工程兼容约束](../AGENTS.md#arkts-与工程兼容约束)。UI 修改同时遵循 [UI 规范](UI_SPEC.md)。

## 类型、对象、函数与组件

1. 禁用 `any`、`unknown`、`ESObject`、`as any`、非空断言和 `as const`；对象字面量必须有类型上下文，使用 `Record<K,V>` 代替索引签名，不使用 `ReturnType`、`Pick`、`Omit` 等不受支持的工具类型。
2. 非 `Record` 对象不使用动态索引；不使用 `in`、`delete`、`Object.keys`、`Object.entries`、`hasOwnProperty` 或运行时新增属性。函数显式声明返回类型；不使用函数内函数声明、`function () {}` 表达式或构造器参数属性，改用文件级 helper、静态方法或箭头函数。
3. `await` 后重新检查所依赖字段和上下文的有效性；`catch (error)` 不标注类型，按需转换为 `BusinessError`。`build()`/`@Builder` 保持声明式 UI，不声明局部变量或执行状态修改及业务副作用，UI 事件和属性表达式按 ArkUI 支持的方式使用。
4. `@Local` 不由父组件初始化，使用 `@Param` 接收输入；不在旧式 `@Component` 中新增 getter，不将组件成员命名为 `width`、`height`、`size`、`opacity`、`backgroundColor` 等框架属性名。`main_pages.json` 登记的每个页面恰好一个 `@Entry`。
5. 平台能力通过 `@kit.*` 导入，ArkUI 全局类型和组件（如 `NavPathStack`、`AppStorage`、`Navigation`、`SymbolGlyph`、`SymbolSpan`）不重复导入。
