# 模块依赖与冲突矩阵

更新时间：2026-07-03

本文件记录当前代码库的真实模块依赖，用于多 Agent 并行开发前判断冲突面。具体字段、函数签名、错误类型和隐式依赖以 `PUBLIC_INTERFACE_CONTRACTS.md` 为准。任何 Agent 修改下列公共接口、模型、服务或工程配置时，必须先在 `AGENT_CHANGE_REGISTRY.md` 登记，并在完成后提交审查。

架构边界、目录职责和禁止偏离项以 `ARCHITECTURE_GUARDRAILS.md` 为准。任何 Agent 引入新技术栈、后端、远程服务、新持久化方式或改变层级职责时，默认至少 HIGH；命中禁止偏离项时为 BLOCKING。

## 技术栈识别

- 平台：原生 iOS。
- UI：SwiftUI。
- 持久化：SwiftData。
- 地图能力：MapKit、CoreLocation。
- 工程：Xcode project，主工程文件为 `QuNaEr.xcodeproj/project.pbxproj`。
- 测试：XCTest，测试 target 为 `QuNaErTests`。

## 核心模块依赖

| 模块 | 关键文件 | 被谁依赖 | 修改风险 |
| --- | --- | --- | --- |
| App 入口 | `QuNaEr/App/QuNaErApp.swift`, `QuNaEr/App/AppRootView.swift`, `QuNaEr/App/RootView.swift` | 全部 UI、SwiftData container 注入、Tab / Navigation 入口 | HIGH |
| SwiftData schema | `QuNaEr/Utilities/AppModelContainerFactory.swift`, `QuNaEr/Models/Trip.swift`, `TripPlace.swift`, `Expense.swift`, `PhotoEntry.swift`, `NoteEntry.swift` | 全部列表、表单、Dashboard、Timeline、Map、Export、测试、Preview 数据 | HIGH |
| Trip 聚合 | `QuNaEr/Models/Trip.swift` | `TripsListView`, `TripFormView`, `TripDashboardView`, `TripTimelineView`, `PlacesListView`, `ExpensesListView`, `PhotosListView`, `NotesListView`, `PhotoEntryService`, `ExportService` | HIGH |
| 地点模型 | `QuNaEr/Models/TripPlace.swift` | `PlacesListView`, `PlaceFormView`, `PlaceDetailView`, `TripMapView`, `TripTimelineView`, `SampleDataFactory`, `TripModulePreviewData` | HIGH |
| 地点分类枚举 | `QuNaEr/Models/Categories.swift` | `PlaceFormView`, `PlacesListView`, `TripMapView`, `SampleDataFactory` | HIGH |
| 费用模型与分类 | `QuNaEr/Models/Expense.swift`, `QuNaEr/Models/Categories.swift` | `ExpenseFormView`, `ExpensesListView`, `ExpenseChartsView`, `ExportService`, `MVPFoundationTests` | HIGH |
| 地点搜索 | `QuNaEr/ViewModels/PlaceSearchViewModel.swift` | `PlaceFormView`, `MapLinkParser` indirectly through `PlaceSearchSelection` | HIGH |
| 地图链接导入 | `QuNaEr/Services/MapLinkParser.swift` | `PlaceFormView`, `PlaceSearchSelection`, MapKit network/search behavior | HIGH |
| 照片保存 | `QuNaEr/Services/ImageStorageService.swift`, `PhotoEntryService.swift` | `PhotosListView`, `TripDashboardView`, `PhotoDetailView`, local file storage | HIGH |
| CSV 导出 | `QuNaEr/Services/ExportService.swift` | `ExpensesListView`, `CSVEncoder`, `MoneyUtilities`, `MVPFoundationTests` | MEDIUM |
| 金额工具 | `QuNaEr/Utilities/MoneyUtilities.swift` | `TripFormView`, `ExpenseFormView`, `ExportService`, `AppTheme.Currency`, `MVPFoundationTests` | HIGH |
| 旅行状态 | `QuNaEr/Models/TripStatus.swift`, `TripStatusFormatter.swift` | `TripsListView`, `TripDashboardView`, `TripStatusTests` | MEDIUM |
| 共享组件/主题 | `QuNaEr/Views/Components/**`, `QuNaEr/Utilities/AppTheme.swift` | 多数业务页面 | HIGH |
| Xcode target | `QuNaEr.xcodeproj/project.pbxproj` | App target、test target、资源接入 | HIGH |
| 当前协调决策 | `CURRENT_COORDINATION_DECISIONS.md` | 所有命中已知冲突热点的 Agent | HIGH |
| Diff 审查协议 | `AGENT_DIFF_REVIEW_PROTOCOL.md` | 所有提交 diff、patch、PR 摘要和完成审查的 Agent | HIGH |
| 同步通知台账 | `AGENT_SYNC_NOTIFICATIONS.md` | 所有需要其他 Agent 重新同步、等待、只读或调整实现的 Agent | HIGH |
| 公共接口契约 | `PUBLIC_INTERFACE_CONTRACTS.md` | 所有修改 schema、类型、服务签名、共享组件和测试缺口的 Agent | HIGH |
| 架构边界 | `ARCHITECTURE_GUARDRAILS.md` | 所有涉及技术栈、目录职责、层级边界、禁止偏离项和架构决策的 Agent | HIGH |

## 当前最高风险接口

### TripPlace 来源字段

当前 `TripPlace` 包含以下来源字段：

- `sourceURL: String?`
- `sourceProvider: String?`
- `coordinateSource: String?`

依赖链：

`TripPlace` -> `PlaceFormView` -> `PlaceSearchSelection` -> `MapLinkParser` -> `MapKit`

冲突规则：

- Schema Agent 修改以上字段前，地点表单 Agent 和地图导入 Agent 必须等待。
- 地点表单 Agent 修改保存逻辑前，Schema Agent 必须确认字段是否进入当前基线。
- 删除、重命名或改变字段语义时，风险为 BLOCKING，除非同步提供迁移说明、表单回归和测试补充。

### PlaceSearchSelection 契约

当前字段：

- `name`
- `address`
- `latitude`
- `longitude`
- `sourceURL`
- `sourceProvider`
- `coordinateSource`

依赖方：

- `PlaceFormView`
- `MapLinkParser`

冲突规则：

- 修改字段名、可选性、初始化器、坐标格式或来源字段优先级时，地点搜索 Agent 必须先通知地点表单 Agent 和地图链接 Agent。
- `MapLinkParser.importPlace(from:)` 返回值或错误类型变化时，`PlaceFormView` 必须同步调整错误提示、保存逻辑和加载状态。

### TripPlaceCategory 展示契约

当前公共属性：

- `displayName`
- `iconName`
- `sortOrder`

依赖方：

- `PlaceFormView.PlaceCategoryGrid`
- `PlacesListView.PlaceCategoryFilter`
- `TripMapView` 分类展示

冲突规则：

- 新增、删除或重排分类时，分类/API Agent 必须同步检查地点表单、地点列表、地图标记和示例数据。
- 修改 enum raw value 时，风险为 BLOCKING，因为会影响已持久化数据。

### AppModelContainerFactory.schema

当前 schema：

- `Trip`
- `TripPlace`
- `Expense`
- `PhotoEntry`
- `NoteEntry`

冲突规则：

- 新增 SwiftData `@Model` 必须同时修改 schema、预览数据、测试和 Xcode target。
- 删除 model 或关系必须提供迁移方案。
- 修改 `Trip` 的 cascade relationship 会影响所有 feature 模块。

## 当前测试覆盖边界

当前测试覆盖：

- `MoneyUtilities`
- `CSVEncoder`
- `ExpenseCategory` raw value fallback
- `TripStatusFormatter`
- `Trip` 状态计算

当前未覆盖但属于高风险：

- `TripPlace` 新增来源字段的初始化、编辑和持久化。
- `PlaceSearchSelection` 字段契约。
- `MapLinkParser.parse(_:)` 和 `importPlace(from:)`。
- `PlaceFormView` 对地图链接、搜索结果、手动输入之间的优先级。
- `TripPlaceCategory.iconName` 和 `sortOrder`。
- `project.pbxproj` 中新增源文件 target membership 的回归检查。

## Agent 协作顺序建议

1. 基线负责人确认当前全仓库文件是否属于初始提交。
2. Schema 整合 Agent 决定 `TripPlace` 来源字段是否保留。
3. 地点模块整合 Agent 统一审查 `PlaceSearchSelection`、`MapLinkParser`、`PlaceFormView`。
4. 分类/API 整合 Agent 审查 `TripPlaceCategory` 的展示属性和排序规则。
5. 工程/测试整合 Agent 确认 target membership 和测试缺口。
6. 所有 Agent 完成登记与审查后，才允许创建初始基线提交。

## 冻结规则

- 当 `TripPlace.swift` 冻结时，`PlaceFormView.swift`、`PlaceSearchViewModel.swift`、`MapLinkParser.swift` 必须只读。
- 当 `PlaceSearchSelection` 冻结时，`PlaceFormView.swift` 和 `MapLinkParser.swift` 必须只读。
- 当 `project.pbxproj` 冻结时，所有新增 Swift 文件不得自行接入 target，必须由工程整合 Agent 统一处理。
- 当 `Categories.swift` 冻结时，所有分类 grid、filter、map annotation 展示不得自行修改分类顺序或图标。
- 当 `CURRENT_COORDINATION_DECISIONS.md` 冻结时，所有 Agent 不得自行改变当前已知冲突热点的先改者、等待者、只读范围或最终整合者。
- 当 `AGENT_DIFF_REVIEW_PROTOCOL.md` 冻结时，所有 Agent 不得自行降低 diff 范围提取、关联度分析、公共契约检查、冲突预警、测试覆盖判断或同步通知要求。
- 当 `AGENT_SYNC_NOTIFICATIONS.md` 冻结时，所有 Agent 不得删除未确认通知；只能追加、确认或阻塞通知。
- 当 `PUBLIC_INTERFACE_CONTRACTS.md` 冻结时，所有 Agent 不得自行改变契约清单中的字段、类型、服务签名、错误类型或隐式依赖，必须由公共接口整合 Agent 统一更新。
- 当 `ARCHITECTURE_GUARDRAILS.md` 冻结时，所有 Agent 不得自行引入 Web/PWA、后端、远程服务、新持久化方式或改变当前 SwiftUI + SwiftData 原生 iOS 架构；必须由多 Agent 协作监控者和用户批准新的架构决策。
