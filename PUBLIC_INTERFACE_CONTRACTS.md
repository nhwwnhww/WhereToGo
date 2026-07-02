# 公共接口契约清单

更新时间：2026-07-03

本文件记录当前代码库中跨模块依赖的公共契约。任何 Agent 修改本文件列出的字段、类型、函数签名、返回结构、错误类型、持久化语义或隐式约定时，必须先在 `AGENT_CHANGE_REGISTRY.md` 登记，并在完成后提交审查信息。

技术栈、目录职责、层级边界和禁止偏离项以 `ARCHITECTURE_GUARDRAILS.md` 为准。公共契约修改如果同时改变架构边界，必须按架构偏离流程处理。

## 技术栈与契约边界

- 平台：原生 iOS。
- UI：SwiftUI。
- 持久化：SwiftData。
- 地图与搜索：MapKit、CoreLocation。
- 本地文件：UIKit image encoding、FileManager。
- 测试：XCTest，测试 target 为 `QuNaErTests`。

以下内容默认视为公共契约：

- SwiftData `@Model` 字段、关系、默认值、唯一约束和 enum raw value。
- `AppModelContainerFactory.schema` 中的 model 列表。
- 被多个模块依赖的 struct / enum 字段、初始化器、计算属性和服务函数签名。
- 导出 CSV 列顺序、文件命名、金额单位换算、图片文件存储路径、错误类型和用户可见错误语义。
- 共享组件 props、全局主题、资源命名和 Xcode target membership。
- 技术栈、持久化方式、服务层职责、ViewModel 状态边界和目录职责。

## SwiftData schema 契约

### `AppModelContainerFactory.schema`

当前 schema：

- `Trip`
- `TripPlace`
- `Expense`
- `PhotoEntry`
- `NoteEntry`

约束：

- 新增、删除、重命名 model 必须同步 `QuNaEr/Utilities/AppModelContainerFactory.swift`、预览数据、测试和 `QuNaEr.xcodeproj/project.pbxproj`。
- 删除 model、关系或持久化字段必须提供迁移方案；默认风险为 BLOCKING。
- 新增字段默认风险为 HIGH；如果字段被 UI、服务和导出同时依赖，按 BLOCKING 冻结处理直到完成登记。

### `Trip`

持久化字段：

- `id: UUID`，唯一。
- `name: String`
- `destination: String`
- `startDate: Date`
- `endDate: Date`
- `budgetMinorUnits: Int`
- `currencyCode: String`
- `createdAt: Date`
- `updatedAt: Date`

关系：

- `places: [TripPlace]`，cascade。
- `expenses: [Expense]`，cascade。
- `photos: [PhotoEntry]`，cascade。
- `notes: [NoteEntry]`，cascade。

依赖方：

- 旅行列表和表单、Dashboard、Timeline、地点、费用、照片、笔记、导出、状态计算和测试。

### `TripPlace`

持久化字段：

- `id: UUID`，唯一。
- `name: String`
- `categoryRaw: String`
- `address: String`
- `latitude: Double?`
- `longitude: Double?`
- `visitDate: Date?`
- `notes: String`
- `sourceURL: String?`
- `sourceProvider: String?`
- `coordinateSource: String?`
- `createdAt: Date`
- `updatedAt: Date`

公共计算契约：

- `category` 从 `categoryRaw` 映射到 `TripPlaceCategory`，非法 raw value 回退为 `.other`。
- `validCoordinate` 只接受纬度 `-90...90`、经度 `-180...180`。
- `hasValidCoordinate` 依赖 `validCoordinate`。

依赖方：

- `PlaceFormView`
- `PlacesListView`
- `PlaceDetailView`
- `TripMapView`
- `TripTimelineView`
- `SampleDataFactory`
- `TripModulePreviewData`

当前冻结点：

- `sourceURL`、`sourceProvider`、`coordinateSource` 尚未完成登记和测试覆盖确认。
- 任何删除、重命名或语义改变都必须先由 Schema 整合 Agent 决定，并通知地点模块、地图链接和测试整合 Agent。

### `Expense`

持久化字段：

- `id: UUID`，唯一。
- `title: String`
- `amountMinorUnits: Int`
- `currencyCode: String`
- `categoryRaw: String`
- `paidAt: Date`
- `notes: String`
- `receiptImageFileName: String?`
- `createdAt: Date`
- `updatedAt: Date`

公共计算契约：

- `category` 从 `categoryRaw` 映射到 `ExpenseCategory`，非法 raw value 回退为 `.other`。
- 金额以 minor units 保存，展示和输入必须通过 `MoneyUtilities`。

依赖方：

- 费用列表、表单、详情、图表、CSV 导出、收据图片清理和 `MVPFoundationTests`。

### `PhotoEntry`

持久化字段：

- `id: UUID`，唯一。
- `title: String`
- `imageFileName: String`
- `capturedAt: Date`
- `latitude: Double?`
- `longitude: Double?`
- `notes: String`
- `createdAt: Date`
- `updatedAt: Date`

依赖方：

- `PhotoEntryService`
- `ImageStorageService`
- 照片列表、详情、Dashboard、旅行删除清理逻辑。

### `NoteEntry`

持久化字段：

- `id: UUID`，唯一。
- `title: String`
- `content: String`
- `createdAt: Date`
- `updatedAt: Date`

依赖方：

- 笔记列表、表单、详情和 Dashboard 时间线。

## 枚举与 raw value 契约

### `TripPlaceCategory`

raw values：

- `attraction`
- `restaurant`
- `hotel`
- `transport`
- `shopping`
- `other`

公共属性：

- `displayName`
- `iconName`
- `sortOrder`

依赖方：

- `PlaceCategoryGrid`
- `PlacesListView` 分类过滤
- `TripMapView` 分类展示
- 示例数据

约束：

- raw value 删除或重命名为 BLOCKING，因为会破坏已持久化 `categoryRaw`。
- `sortOrder` 和 `iconName` 变化必须同步地点表单、地点列表和地图展示。

### `ExpenseCategory`

raw values：

- `transport`
- `fuel`
- `accommodation`
- `food`
- `ticket`
- `shopping`
- `other`

公共属性：

- `displayName`
- `iconName`
- `sortOrder`

依赖方：

- 费用表单、费用列表过滤、费用图表、CSV 导出和 `MVPFoundationTests`。

约束：

- raw value 删除或重命名为 BLOCKING。
- CSV 导出依赖 `displayName`，展示文案变化需要同步导出说明和测试。

### `TripStatus`

raw values：

- `upcoming`
- `ongoing`
- `completed`

公共行为：

- `Trip.status(relativeTo:)`
- `Trip.daysRemaining(relativeTo:)`
- `Trip.durationDays`
- `Trip.normalizedDateRange(calendar:)`
- `TripStatusFormatter.presentation(for:relativeTo:)`
- `TripStatusPresentation.fullText`

依赖方：

- 旅行列表、Dashboard 状态卡和 `TripStatusTests`。

## 地点搜索契约

### `PlaceSearchSuggestion`

公共字段与属性：

- `completion: MKLocalSearchCompletion`
- `id: String`
- `title: String`
- `subtitle: String`

依赖方：

- `PlaceSearchViewModel`
- `PlaceFormView`

### `PlaceSearchSelection`

公共字段：

- `name: String`
- `address: String`
- `latitude: Double`
- `longitude: Double`
- `sourceURL: String?`
- `sourceProvider: String?`
- `coordinateSource: String?`

公共属性和初始化器：

- `coordinate: CLLocationCoordinate2D`
- `coordinateText: String`
- `init(name:address:latitude:longitude:sourceURL:sourceProvider:coordinateSource:)`
- `init?(mapItem:fallbackTitle:fallbackSubtitle:sourceURL:sourceProvider:coordinateSource:)`

依赖方：

- `PlaceFormView`
- `MapLinkParser`

约束：

- 字段名、可选性、默认来源值、坐标格式和初始化器变化为 HIGH。
- 删除来源字段或改变手动输入、搜索、地图链接之间的优先级为 BLOCKING，直到地点表单和地图链接逻辑同步。

### `PlaceSearchViewModel`

公共状态：

- `suggestions: [PlaceSearchSuggestion]`
- `state: PlaceSearchState`
- `isResolvingSelection: Bool`
- `selectionErrorMessage: String?`

公共方法：

- `updateQuery(_:)`
- `clearSuggestions()`
- `resolve(_:) async -> PlaceSearchSelection?`

依赖方：

- `PlaceFormView`

隐式契约：

- 查询防抖为 300ms。
- `resolve(_:)` 会取消旧搜索，并以 `selectionErrorMessage` 暴露用户可见错误。
- 依赖 MapKit 网络和系统搜索结果；测试需要隔离异步/网络行为或抽象搜索依赖。

## 地图链接契约

### `MapLinkParser`

公共类型和函数：

- `MapLinkParser.ImportError.unrecognized`
- `MapLinkParser.ImportError.shortLinkFailed`
- `static func importPlace(from text: String) async throws -> PlaceSearchSelection`
- `static func parse(_ url: URL) -> ParsedMapLink?`

公开返回结构：

- `ParsedMapLink.name: String?`
- `ParsedMapLink.address: String?`
- `ParsedMapLink.coordinate: CLLocationCoordinate2D?`
- `ParsedMapLink.sourceURL: String`
- `ParsedMapLink.provider: String`

支持范围：

- Apple Maps 链接。
- Google Maps 链接。
- `maps.app.goo.gl` 和 `goo.gl/maps` 短链接解析。

依赖方：

- `PlaceFormView`
- `PlaceSearchSelection`
- MapKit / URLSession 网络行为

约束：

- `importPlace(from:)` 的返回类型、错误类型、短链接行为、provider 文案或 `coordinateSource` 文案变化必须同步地点表单错误处理和保存逻辑。
- 短链接解析依赖网络；测试必须覆盖可纯解析的 `parse(_:)`，并明确 `importPlace(from:)` 的网络风险。

## 服务契约

### `ExportService` 与 `CSVEncoder`

公共函数：

- `ExportService.exportExpensesCSV(for:) throws -> URL`
- `CSVEncoder.line(fields:) -> String`

CSV 列顺序：

1. `Date`
2. `Title`
3. `Category`
4. `Amount`
5. `Currency`
6. `Notes`
7. `ReceiptImageFileName`

隐式契约：

- 文件写入 `FileManager.default.temporaryDirectory`。
- 文件名格式为 `<safe-trip-name>-expenses-<yyyyMMdd-HHmm>.csv`。
- CSV 日期格式为 `yyyy-MM-dd HH:mm`，locale 为 `en_US_POSIX`。
- 金额导出依赖 `MoneyUtilities.decimal(fromMinorUnits:currencyCode:)` 和 currency fraction digits。

### `MoneyUtilities`

公共函数：

- `decimal(fromMinorUnits:currencyCode:) -> Decimal`
- `decimal(fromMinorUnits:fractionDigits:) -> Decimal`
- `minorUnits(from:currencyCode:) -> Int`
- `minorUnits(from:fractionDigits:) -> Int`
- `formattedCurrency(minorUnits:currencyCode:locale:) -> String`
- `decimal(fromUserInput:locale:) -> Decimal?`
- `inputText(fromMinorUnits:currencyCode:locale:) -> String`
- `fractionDigits(for:) -> Int`

依赖方：

- 旅行预算输入、费用输入、导出、主题货币格式和 `MVPFoundationTests`。

约束：

- 舍入方式、货币小数位和输入解析变化为 HIGH。
- 默认货币或 minor unit 语义变化必须同步所有金额表单和测试。

### `ImageStorageService`

公共函数：

- `saveImage(_:compressionQuality:) throws -> String`
- `loadImage(fileName:) -> UIImage?`
- `deleteImage(fileName:) throws`
- `deleteImages(fileNames:) throws`
- `imageURL(fileName:) -> URL`

公共错误：

- `ImageStorageError.jpegEncodingFailed`

隐式契约：

- 图片保存为 `.jpg`。
- 默认目录为 Application Support 下的 `images`，不可用时回退临时目录。
- `safeFileName(from:)` 只保留 lastPathComponent。

依赖方：

- 照片列表、照片详情、费用收据、旅行删除清理、`PhotoEntryService`。

### `PhotoEntryService`

公共错误：

- `PhotoEntrySaveError.imageSaveFailed`
- `PhotoEntrySaveError.modelSaveFailed`
- `PhotoEntrySaveError.cleanupFailed`
- `PhotoEntrySaveError.userMessage`

公共函数：

- `addPhoto(_:to:in:title:capturedAt:) throws -> PhotoEntry`

隐式契约：

- 先保存图片文件，再插入 `PhotoEntry`，然后追加到 `Trip.photos` 并保存 `ModelContext`。
- 模型保存失败时必须尝试回滚数组、删除 model 并清理图片文件。
- `trip.updatedAt` 使用 `capturedAt` 更新。

## 共享 UI 与配置契约

以下区域不逐项列出 props，但默认属于公共契约：

- `QuNaEr/Views/Components/**`
- `QuNaEr/Utilities/AppTheme.swift`
- `QuNaEr/Resources/Assets.xcassets/**`
- `QuNaEr/App/QuNaErApp.swift`
- `QuNaEr/App/AppRootView.swift`
- `QuNaEr/App/RootView.swift`
- `QuNaEr.xcodeproj/project.pbxproj`

约束：

- 共享组件初始化参数、binding 类型、样式语义和资源名称变化必须同步所有调用方。
- App 入口、Tab / Navigation、ModelContainer 注入、target membership 或资源构建阶段变化为 HIGH。
- 多个 Agent 同时修改上述区域时，必须冻结并指定整合 Agent。

## 测试缺口

当前已有测试覆盖：

- `MoneyUtilities`
- `CSVEncoder`
- `ExpenseCategory` raw value fallback
- `TripStatusFormatter`
- `Trip` 状态计算

当前未覆盖但属于公共契约：

- `TripPlace.sourceURL`、`sourceProvider`、`coordinateSource` 的初始化、编辑和持久化。
- `PlaceSearchSelection` 字段和初始化器。
- `MapLinkParser.parse(_:)` 和 `importPlace(from:)` 的成功、失败、短链接和 provider 行为。
- `PlaceFormView` 对地图链接、搜索结果、手动输入之间的优先级。
- `TripPlaceCategory.iconName` 和 `sortOrder`。
- `PhotoEntryService` 图片保存失败、模型保存失败和清理失败分支。
- `ImageStoragePathResolver` 文件名安全处理和兼容加载路径。
- `ExportService.exportExpensesCSV(for:)` 文件命名、列顺序和金额格式。
- `project.pbxproj` 中新增源码和测试文件 target membership 的回归检查。

## 变更同步规则

修改本文件列出的任一契约时，完成审查必须包含：

- 修改的公共接口。
- 修改的类型定义。
- 修改的 API 契约。
- 修改的数据库结构。
- 修改的隐式依赖。
- 已同步通知的 Agent。
- 已运行的测试。
- 未覆盖的风险。

如果变更涉及 SwiftData schema、`PlaceSearchSelection`、`MapLinkParser`、enum raw value、共享组件、Xcode 工程文件或测试 target，合并建议默认为“暂缓合并”，直到整合 Agent 完成统一审查。
