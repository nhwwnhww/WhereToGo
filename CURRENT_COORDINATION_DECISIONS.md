# 当前协调决策清单

更新时间：2026-07-03

本文件记录当前仓库已知冲突热点的具体协作裁决。它把 `CONFLICT_RESOLUTION_PLAYBOOK.md` 的通用规则落到当前文件、模块和登记项上。任何 Agent 开工前必须先检查本文件；命中下列决策时，必须按本文件判断谁先改、谁等待、谁只读、谁最终整合。

## 当前总决策

- 当前阶段：初始基线未建立。
- 当前主结论：所有业务功能开发只读等待。
- 允许动作：基线确认、登记补齐、完成审查补齐、协作治理、构建测试验证和初始提交准备。
- 禁止动作：未登记修改业务源码、未指定整合 Agent 修改冻结区、绕过审计脚本合并。

## 决策 DEC-001：初始基线归属

涉及文件：

- 全仓库当前未跟踪文件。
- `BASELINE_CANDIDATE_MANIFEST.md`
- `AGENT_CHANGE_REGISTRY.md`
- `MULTI_AGENT_STATUS.md`

当前状态：BLOCKING。

先改者：基线负责人。

等待者：

- Schema 整合 Agent。
- 地点模块整合 Agent。
- 分类/API 整合 Agent。
- 工程/测试整合 Agent。
- 所有业务 UI Agent。

只读范围：

- `QuNaEr/**`
- `QuNaErTests/**`
- `QuNaEr.xcodeproj/project.pbxproj`
- `README.md`

最终整合者：基线负责人。

必须完成：

- 补齐 `REG-001`。
- 确认哪些文件进入初始提交。
- 确认哪些文件是后续功能变更。
- 确认协作治理文件是否进入初始基线。
- 运行 `MERGE_GATE_CHECKLIST.md` Gate 5 的验证命令。

解除条件：

- `REG-001` 状态不再是 MISSING。
- 初始提交完成。
- `bash Scripts/audit_agent_registry.sh` 不再因为初始基线缺失失败。

## 决策 DEC-002：Xcode 工程文件和 target membership

涉及文件：

- `QuNaEr.xcodeproj/project.pbxproj`
- 新增 Swift 文件。
- 新增测试文件。
- 新增资源文件。

当前状态：HIGH，初始基线前为 BLOCKING。

先改者：工程整合 Agent。

等待者：

- 功能 Agent。
- 测试 Agent。
- 资源 Agent。

只读范围：

- `QuNaEr.xcodeproj/project.pbxproj`
- 所有未登记新增源码、测试和资源的 target 接入。

最终整合者：工程整合 Agent。

必须完成：

- 补齐 `REG-005`。
- 确认 `PlaceSearchViewModel.swift`、`MapLinkParser.swift`、`MVPFoundationTests.swift`、`TripStatusTests.swift` target membership。
- 运行 `xcodebuild -list -project QuNaEr.xcodeproj`。
- 运行 app build 或 test，确认 target membership。

解除条件：

- 工程整合 Agent 完成审查。
- `project.pbxproj` 通过 `plutil -lint`。
- 相关 build/test 通过。

## 决策 DEC-003：TripPlace 来源字段 schema

涉及文件：

- `QuNaEr/Models/TripPlace.swift`
- `QuNaEr/Utilities/AppModelContainerFactory.swift`
- `QuNaEr/Utilities/SampleDataFactory.swift`
- `QuNaEr/Utilities/TripModulePreviewData.swift`
- `QuNaEr/Views/Places/PlaceFormView.swift`
- `QuNaErTests/**`
- `PUBLIC_INTERFACE_CONTRACTS.md`

当前状态：HIGH，未登记时为 BLOCKING。

先改者：Schema 整合 Agent。

等待者：

- 地点表单 Agent。
- 地点搜索 Agent。
- 地图链接 Agent。
- 测试整合 Agent。

只读范围：

- `sourceURL`
- `sourceProvider`
- `coordinateSource`
- 依赖上述字段的表单保存、编辑、预览和测试逻辑。

最终整合者：Schema 整合 Agent。

必须完成：

- 补齐 `REG-002`。
- 决定来源字段是否进入当前基线。
- 如保留字段，补迁移/兼容说明和测试计划。
- 如回退字段，同步清理 `PlaceFormView`、`PlaceSearchSelection`、`MapLinkParser` 和公共契约。

解除条件：

- `REG-002` 完成审查。
- `PUBLIC_INTERFACE_CONTRACTS.md` 与实际 schema 一致。
- 测试整合 Agent 确认测试缺口已覆盖或已登记为未覆盖风险。

## 决策 DEC-004：地点搜索与地图链接导入

涉及文件：

- `QuNaEr/ViewModels/PlaceSearchViewModel.swift`
- `QuNaEr/Services/MapLinkParser.swift`
- `QuNaEr/Views/Places/PlaceFormView.swift`
- `QuNaEr/Models/TripPlace.swift`
- `QuNaEr.xcodeproj/project.pbxproj`
- `PUBLIC_INTERFACE_CONTRACTS.md`

当前状态：HIGH，未登记时为 BLOCKING。

先改者：公共接口整合 Agent。

等待者：

- 地图链接整合 Agent。
- 地点表单 Agent。
- 测试整合 Agent。

只读范围：

- `PlaceSearchSelection`
- `PlaceSearchViewModel.resolve(_:)`
- `MapLinkParser.importPlace(from:)`
- 地图链接导入与手动输入的来源字段优先级。

最终整合者：地点模块整合 Agent。

必须完成：

- 补齐 `REG-003`。
- 确认 `PlaceSearchSelection` 字段契约。
- 确认 `MapLinkParser.ImportError`、短链接行为和 provider 文案。
- 确认 `PlaceFormView` 保存、编辑、显示和错误状态。
- 补齐解析器、表单保存优先级和 source field 回归测试计划。

解除条件：

- `REG-003` 完成审查。
- 公共契约、服务行为和 UI 保存逻辑一致。
- 工程整合 Agent 确认相关文件已加入 target。

## 决策 DEC-005：分类展示契约

涉及文件：

- `QuNaEr/Models/Categories.swift`
- `QuNaEr/Views/Places/PlaceFormView.swift`
- `QuNaEr/Views/Places/PlacesListView.swift`
- `QuNaEr/Views/Map/TripMapView.swift`
- `QuNaEr/Utilities/SampleDataFactory.swift`
- `PUBLIC_INTERFACE_CONTRACTS.md`

当前状态：HIGH。

先改者：分类/API 整合 Agent。

等待者：

- 地点表单 Agent。
- 地点列表 Agent。
- 地图展示 Agent。
- 测试整合 Agent。

只读范围：

- `TripPlaceCategory` raw values。
- `TripPlaceCategory.displayName`
- `TripPlaceCategory.iconName`
- `TripPlaceCategory.sortOrder`

最终整合者：分类/API 整合 Agent。

必须完成：

- 补齐 `REG-004`。
- 确认 raw value 是否稳定。
- 确认图标和排序是否为公共契约。
- 同步地点表单、地点列表、地图展示和示例数据。

解除条件：

- `REG-004` 完成审查。
- 无 raw value 删除或重命名；如有，必须提供迁移方案。
- 分类展示测试或手工验证计划已登记。

## 决策 DEC-006：测试覆盖和测试 target

涉及文件：

- `QuNaErTests/MVPFoundationTests.swift`
- `QuNaErTests/TripStatusTests.swift`
- `QuNaEr.xcodeproj/project.pbxproj`
- `PUBLIC_INTERFACE_CONTRACTS.md`
- `AGENT_DIFF_REVIEW_PROTOCOL.md`

当前状态：HIGH。

先改者：工程/测试整合 Agent。

等待者：

- Schema 整合 Agent。
- 地点模块整合 Agent。
- 分类/API 整合 Agent。
- 业务 UI Agent。

只读范围：

- 测试 target membership。
- 公共契约测试覆盖声明。
- 未覆盖风险的解除。

最终整合者：工程/测试整合 Agent。

必须完成：

- 补齐 `REG-005`。
- 确认当前 11 个测试覆盖范围。
- 明确 `TripPlace` 来源字段、`PlaceSearchSelection`、`MapLinkParser`、`PlaceFormView`、`TripPlaceCategory.iconName` 和 `sortOrder` 的测试缺口。
- 运行 `xcodebuild -project QuNaEr.xcodeproj -scheme QuNaEr -destination 'platform=iOS Simulator,name=iPhone 17' test`，或登记不可运行原因。

解除条件：

- `REG-005` 完成审查。
- 测试 target membership 已确认。
- 未覆盖风险已补测或明确登记。

## 决策 DEC-007：协作治理文件

涉及文件：

- `AGENTS.md`
- `ACTIVE_AGENT_TASKS.md`
- `AGENT_CHANGE_REGISTRY.md`
- `AGENT_DIFF_REVIEW_PROTOCOL.md`
- `AGENT_SUBMISSION_PROTOCOL.md`
- `AGENT_SYNC_NOTIFICATIONS.md`
- `ARCHITECTURE_GUARDRAILS.md`
- `BASELINE_CANDIDATE_MANIFEST.md`
- `BRANCH_STRATEGY.md`
- `CONFLICT_RESOLUTION_PLAYBOOK.md`
- `CURRENT_COORDINATION_DECISIONS.md`
- `MERGE_GATE_CHECKLIST.md`
- `MODULE_DEPENDENCY_MAP.md`
- `MULTI_AGENT_STATUS.md`
- `PUBLIC_INTERFACE_CONTRACTS.md`
- `Scripts/audit_agent_registry.sh`

当前状态：HIGH。

先改者：多 Agent 协作监控者。

等待者：

- 所有需要降低准入规则的 Agent。降低规则不允许直接执行。

只读范围：

- 删除既有 gate。
- 删除既有冻结区。
- 删除或放宽当前 SwiftUI + SwiftData 原生 iOS 架构边界。
- 降低审计脚本阻塞判定。
- 放宽 `main` 保护。

最终整合者：多 Agent 协作监控者。

必须完成：

- 只追加更严格或更具体的监控规则。
- 修改审计脚本后运行 `bash -n Scripts/audit_agent_registry.sh`。
- 运行 `bash Scripts/audit_agent_registry.sh` 并报告预期 BLOCKING。
- 运行 `git diff --check`。
- 涉及架构边界时确认 `ARCHITECTURE_GUARDRAILS.md`、`AGENT_SUBMISSION_PROTOCOL.md`、`AGENT_DIFF_REVIEW_PROTOCOL.md` 和审计脚本保持一致。
- 需要通知其他 Agent 重新同步时，在 `AGENT_SYNC_NOTIFICATIONS.md` 追加 `SYNC-*` 记录。

解除条件：

- 治理变更不降低准入要求。
- 审计脚本语法通过。
- 新增治理文件已被审计脚本要求存在并检查核心章节。
- 架构边界文件已进入保护区、基线候选清单和脚本章节检查。

## 缺失信息

当前无法解除 BLOCKING 的缺失信息：

- 基线负责人姓名。
- `REG-001` 完整登记。
- `REG-002` 至 `REG-005` 的整合 Agent 姓名。
- `TripPlace` 来源字段是否进入初始基线。
- 地点搜索和地图链接导入是否进入初始基线。
- 当前 11 个测试的正式完成审查。
- 初始提交前最终验证命令输出。

缺失以上信息时，合并建议必须保持“暂缓合并”。
