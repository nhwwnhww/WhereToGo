# 架构边界与偏离检查清单

更新时间：2026-07-03

本文件记录“玩啥儿”当前代码库的架构边界。任何 Agent 开工登记、diff 审查或完成审查时，如果变更触碰本文件列出的边界，必须按 HIGH 或 BLOCKING 风险处理，并同步更新 `AGENT_CHANGE_REGISTRY.md`、`AGENT_DIFF_REVIEW_PROTOCOL.md`、`PUBLIC_INTERFACE_CONTRACTS.md`、`CURRENT_COORDINATION_DECISIONS.md` 和必要测试。

## 当前架构事实

- 项目类型：原生 iOS App。
- UI 框架：SwiftUI。
- 持久化：SwiftData。
- 地图能力：MapKit、CoreLocation。
- 图片能力：UIKit image picker / image encoding、FileManager 本地存储。
- 测试：XCTest，测试 target 为 `QuNaErTests`。
- 工程：Xcode project，主工程文件为 `QuNaEr.xcodeproj/project.pbxproj`。
- 当前没有 Web、React、PWA、后端服务、远程数据库、同步服务或 package manager 依赖清单。

## 当前目录职责

| 目录 / 文件 | 职责 | 偏离风险 |
| --- | --- | --- |
| `QuNaEr/App/**` | App 入口、ModelContainer 注入、Tab / Navigation 根入口 | HIGH |
| `QuNaEr/Models/**` | SwiftData `@Model`、持久化字段、enum raw value、模型计算属性 | HIGH |
| `QuNaEr/Services/**` | 导出、地图链接解析、本地图片存储、照片保存事务 | HIGH |
| `QuNaEr/ViewModels/**` | MapKit 搜索状态、搜索结果选择和 UI 可观察状态 | HIGH |
| `QuNaEr/Utilities/**` | SwiftData 容器、预览数据、主题、金额、状态格式化 | MEDIUM / HIGH |
| `QuNaEr/Views/**` | SwiftUI 页面、局部 UI 状态、用户交互、ModelContext 调用 | MEDIUM |
| `QuNaEr/Views/Components/**` | 共享组件和跨页面 UI API | HIGH |
| `QuNaEr/Resources/**` | App 资源和颜色资产 | HIGH |
| `QuNaErTests/**` | 公共契约、工具、模型行为和回归测试 | HIGH |
| `QuNaEr.xcodeproj/project.pbxproj` | target membership、资源、构建设置 | HIGH |
| 协作治理文件 | 多 Agent 登记、审查、同步、冲突和合并 gate | HIGH |

## 允许的架构方向

- 继续保持原生 SwiftUI + SwiftData 架构。
- App 入口只负责容器注入、根导航和跨 App 生命周期。
- SwiftData schema 由 `QuNaEr/Models/**` 和 `AppModelContainerFactory.schema` 共同定义。
- 服务层负责可复用副作用和外部能力，例如 MapKit 解析、CSV 导出、图片存储和照片保存事务。
- ViewModel 负责可观察状态和异步 UI 状态，不应持久化 schema 或改变全局配置。
- Views 负责用户交互、局部表单状态、导航和调用已登记的模型/服务契约。
- Utilities 放置无 UI 的格式化、金额换算、预览容器、样例数据和轻量跨模块工具。
- 公共字段、服务签名、错误类型和隐式依赖必须同步 `PUBLIC_INTERFACE_CONTRACTS.md`。

## 禁止的架构偏离

以下变更默认 BLOCKING，除非用户明确要求并完成新的架构决策登记：

- 引入 React、Vite、Next.js、PWA、WebView 作为主要产品实现。
- 新增 `package.json`、`pnpm-lock.yaml`、`package-lock.json`、`yarn.lock`、`bun.lock`、`vite.config.*`、`next.config.*`、`tsconfig.json`、`node_modules/**` 等 Web / Node package manager 或构建配置。
- 新增 `prisma/**`、`server/**`、`src/api/**`、`src/router/**`、`src/store/**`、`src/types/**`、`public/**`、`pages/**`、`app/api/**` 等后端、Web 路由、前端状态或 Web 静态资源目录。
- 引入后端服务、远程数据库、同步服务、账号系统或联网持久化作为当前 MVP 依赖。
- 绕过 SwiftData，新增独立本地数据库、JSON 数据库或全局单例数据存储。
- 在没有迁移说明的情况下删除、重命名或改变 SwiftData 持久化字段语义。
- 多个 Agent 并行修改 `project.pbxproj`、SwiftData schema、公共类型或共享组件 API。
- 把后续功能变更伪装成初始基线。
- 降低 `Scripts/audit_agent_registry.sh`、`MERGE_GATE_CHECKLIST.md` 或本文件中的准入要求。

以下变更默认 HIGH：

- 新增 Swift 文件、资源或测试 target membership。
- 新增服务层副作用，例如文件系统、网络、MapKit、照片、导出或分享能力。
- 修改共享组件 initializer、binding、样式语义或资源名称。
- 修改 App 入口、Tab / Navigation、ModelContainer 注入或 Preview 容器。
- 修改金额、CSV、图片存储、地图链接、地点搜索或状态格式化契约。

## 层级边界

### App 层

允许：

- 创建并注入 `ModelContainer`。
- 维护根窗口、Tab、Navigation 根入口。

禁止：

- 在 App 层直接写业务数据。
- 在 App 层实现具体功能模块逻辑。
- 在未登记情况下修改 `AppRootView` 的 Tab / Navigation 契约。

### Model 层

允许：

- 定义 SwiftData `@Model` 和稳定计算属性。
- 将 enum raw value 映射到 typed enum，并提供兼容 fallback。

禁止：

- 在 `@Model` 中执行网络、文件系统、UI 或 MapKit 搜索副作用。
- 未登记修改持久化字段、关系、默认值、唯一约束或 enum raw value。

### Service 层

允许：

- 封装 MapKit、URLSession、FileManager、UIImage encoding、CSV 导出等副作用。
- 对外暴露稳定服务函数、错误类型和返回结构。

禁止：

- 隐式修改 SwiftData schema。
- 在未更新公共契约时改变服务签名、错误类型、返回结构或文件格式。
- 在多个服务之间创建循环依赖。

### ViewModel 层

允许：

- 管理搜索、解析、加载、错误和选择状态。
- 将服务结果转换为 UI 可消费状态。

禁止：

- 持有全局持久化状态或绕过 SwiftData modelContext。
- 未登记修改公共选择类型，例如 `PlaceSearchSelection`。

### View 层

允许：

- 使用 `@Query`、`@Environment(\.modelContext)`、局部 `@State` 和表单校验。
- 调用已登记的服务、工具和 ViewModel 契约。

禁止：

- 在多个页面复制公共业务规则，导致接口语义分叉。
- 在未登记情况下改变共享组件 API、公共字段优先级或服务错误处理。
- 在 View 中引入新的全局数据源、远程 API 或独立持久化。

### Utility 层

允许：

- 提供金额换算、格式化、预览容器、样例数据和主题常量。

禁止：

- 在工具函数中隐藏写数据库、写文件、网络请求或 target 配置副作用。
- 在未同步调用方时改变格式化、金额单位、默认货币或状态文案契约。

## Agent 审查要求

任何 Agent 的开工登记必须说明是否涉及：

- App 入口 / Navigation。
- SwiftData schema。
- 公共类型 / enum raw value。
- Service 签名 / 错误类型 / 返回结构。
- ViewModel 状态契约。
- 共享组件 API。
- 工程文件 / target membership。
- 测试 target 或公共测试覆盖。
- 协作治理规则。

完成审查必须说明：

- 是否保持当前 SwiftUI + SwiftData 架构。
- 是否新增外部依赖、后端、远程服务或新的持久化方式。
- 是否修改公共契约并同步 `PUBLIC_INTERFACE_CONTRACTS.md`。
- 是否需要追加 `AGENT_SYNC_NOTIFICATIONS.md`。
- 是否需要更新 `MODULE_DEPENDENCY_MAP.md` 或 `CURRENT_COORDINATION_DECISIONS.md`。

## 架构偏离处理

- 信息不足：REJECTED，要求补齐涉及层级、公共契约和测试说明。
- 命中 HIGH 区域但未登记：BLOCKING。
- 引入禁止的技术方向：BLOCKING，除非用户明确批准新的架构决策。
- 修改公共契约但未同步公共契约清单和通知台账：BLOCKING。
- 修改 App 入口、schema、target membership 或共享组件 API：需要指定整合 Agent。
- 缺少测试或无法证明覆盖对应层级：至少 HIGH。
- 审计脚本发现 Web / Node / Prisma / 后端路径：BLOCKING，必须回退或提交用户批准的新架构决策。
