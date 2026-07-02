# 初始基线候选清单

更新时间：2026-07-03

本文件供 `REG-001：初始工程基线确认` 使用。它不是初始提交本身，而是基线负责人确认当前未跟踪文件归属的检查清单。任何文件在进入初始提交前，都必须被确认是“初始工程基线”或“后续功能变更”。

## 当前判定

- 当前分支：`main`。
- Git 状态：尚无初始提交。
- 当前所有列出的文件均为未跟踪文件。
- 当前结论：不得继续功能开发；先确认本清单并补齐 `AGENT_CHANGE_REGISTRY.md` 中的 `REG-001`。

## 基线负责人必须确认

1. 以下文件是否全部进入初始提交。
2. 哪些文件属于后续功能变更，应在初始提交前移出或回退。
3. 协作治理文件是否作为项目基线的一部分提交。
4. `TripPlace` 来源字段、地点搜索和地图链接导入是否属于初始范围。
5. `ARCHITECTURE_GUARDRAILS.md` 是否作为架构边界基线提交。
6. `AGENT_DIFF_REVIEW_PROTOCOL.md` 是否作为 Agent diff 审查协议基线提交。
7. `AGENT_SUBMISSION_PROTOCOL.md` 是否作为 Agent 登记和审查协议基线提交。
8. `AGENT_SYNC_NOTIFICATIONS.md` 是否作为 Agent 同步通知台账基线提交。
9. `CURRENT_COORDINATION_DECISIONS.md` 是否作为当前协调决策基线提交。
10. `PUBLIC_INTERFACE_CONTRACTS.md` 是否作为公共契约基线提交。
11. 初始提交前是否重新运行 `bash Scripts/audit_agent_registry.sh`、`xcodebuild -list -project QuNaEr.xcodeproj`、`git diff --check`、`plutil -lint QuNaEr.xcodeproj/project.pbxproj` 和资产 JSON 检查。

## 协作治理文件

| 文件 | 建议归属 | 风险 | 需要确认的问题 |
| --- | --- | --- | --- |
| `.gitignore` | 初始基线候选 | LOW | 是否覆盖 Xcode / Swift 常见生成物。 |
| `README.md` | 初始基线候选 | HIGH | 是否代表当前 MVP 范围，是否包含未确认功能承诺。 |
| `AGENTS.md` | 初始基线候选 | HIGH | 是否作为多 Agent 规则源提交。 |
| `ARCHITECTURE_GUARDRAILS.md` | 初始基线候选 | HIGH | 是否作为原生 iOS / SwiftUI / SwiftData 架构边界和偏离检查清单提交。 |
| `AGENT_DIFF_REVIEW_PROTOCOL.md` | 初始基线候选 | HIGH | 是否作为 Agent diff、patch、PR 摘要和完成审查的影响分析协议提交。 |
| `AGENT_SUBMISSION_PROTOCOL.md` | 初始基线候选 | HIGH | 是否作为 Agent 开工登记和完成审查有效性协议提交。 |
| `AGENT_SYNC_NOTIFICATIONS.md` | 初始基线候选 | HIGH | 是否作为 Agent 重新同步、等待、只读和通知确认台账提交。 |
| `AGENT_CHANGE_REGISTRY.md` | 初始基线候选 | HIGH | 是否作为登记台账提交，历史条目是否允许后续追加。 |
| `ACTIVE_AGENT_TASKS.md` | 初始基线候选 | HIGH | 是否作为活跃 Agent 和文件占用看板提交。 |
| `BRANCH_STRATEGY.md` | 初始基线候选 | HIGH | 是否作为 main、Agent 分支和整合分支规则提交。 |
| `CONFLICT_RESOLUTION_PLAYBOOK.md` | 初始基线候选 | HIGH | 是否作为通用冲突裁决规则提交。 |
| `CURRENT_COORDINATION_DECISIONS.md` | 初始基线候选 | HIGH | 是否作为当前冲突热点的具体先后顺序、只读范围和最终整合者清单提交。 |
| `MERGE_GATE_CHECKLIST.md` | 初始基线候选 | HIGH | 是否作为合并准入 gate 提交。 |
| `MODULE_DEPENDENCY_MAP.md` | 初始基线候选 | HIGH | 是否作为模块依赖与冲突矩阵提交。 |
| `PUBLIC_INTERFACE_CONTRACTS.md` | 初始基线候选 | HIGH | 是否作为公共接口契约清单提交，是否覆盖当前 schema、类型、服务签名和测试缺口。 |
| `MULTI_AGENT_STATUS.md` | 初始基线候选 | HIGH | 是否作为当前协作状态台账提交。 |
| `Scripts/audit_agent_registry.sh` | 初始基线候选 | HIGH | 是否作为合并前协作审计脚本提交。 |

## Xcode 工程与 App 入口

| 文件 | 建议归属 | 风险 | 需要确认的问题 |
| --- | --- | --- | --- |
| `QuNaEr.xcodeproj/project.pbxproj` | 初始基线候选 | HIGH | target membership 是否完整，是否包含所有源码和测试。 |
| `QuNaEr/App/QuNaErApp.swift` | 初始基线候选 | HIGH | SwiftData container 注入是否是当前架构基线。 |
| `QuNaEr/App/AppRootView.swift` | 初始基线候选 | HIGH | Tab / Navigation 入口是否是当前产品基线。 |
| `QuNaEr/App/RootView.swift` | 初始基线候选 | HIGH | 是否仍被使用，是否与 `AppRootView` 重复。 |

## SwiftData 模型

| 文件 | 建议归属 | 风险 | 需要确认的问题 |
| --- | --- | --- | --- |
| `QuNaEr/Models/.gitkeep` | 初始基线候选 | LOW | 如果目录已有源码，是否仍需要保留。 |
| `QuNaEr/Models/Trip.swift` | 初始基线候选 | HIGH | cascade relationships 是否稳定。 |
| `QuNaEr/Models/TripPlace.swift` | 待确认 | HIGH | `sourceURL`、`sourceProvider`、`coordinateSource` 是否进入初始 schema。 |
| `QuNaEr/Models/Expense.swift` | 初始基线候选 | HIGH | 费用字段和分类 raw value 是否稳定。 |
| `QuNaEr/Models/PhotoEntry.swift` | 初始基线候选 | HIGH | 图片文件名和坐标字段是否稳定。 |
| `QuNaEr/Models/NoteEntry.swift` | 初始基线候选 | HIGH | 标题和内容字段是否稳定。 |
| `QuNaEr/Models/TripStatus.swift` | 初始基线候选 | MEDIUM | 状态计算语义是否稳定。 |
| `QuNaEr/Models/Categories.swift` | 待确认 | HIGH | `TripPlaceCategory.iconName`、`sortOrder` 是否为稳定公共契约。 |

## Services / ViewModels / Utilities

| 文件 | 建议归属 | 风险 | 需要确认的问题 |
| --- | --- | --- | --- |
| `QuNaEr/Services/.gitkeep` | 初始基线候选 | LOW | 如果目录已有源码，是否仍需要保留。 |
| `QuNaEr/Services/ExportService.swift` | 初始基线候选 | MEDIUM | CSV 格式是否为稳定导出契约。 |
| `QuNaEr/Services/ImageStorageService.swift` | 初始基线候选 | HIGH | 本地图片路径和清理策略是否稳定。 |
| `QuNaEr/Services/PhotoEntryService.swift` | 初始基线候选 | HIGH | 图片保存、模型写入和回滚策略是否稳定。 |
| `QuNaEr/Services/MapLinkParser.swift` | 待确认 | HIGH | 地图链接导入是否属于初始范围，是否补测试。 |
| `QuNaEr/ViewModels/.gitkeep` | 初始基线候选 | LOW | 如果目录已有源码，是否仍需要保留。 |
| `QuNaEr/ViewModels/PlaceSearchViewModel.swift` | 待确认 | HIGH | `PlaceSearchSelection` 是否为公共契约。 |
| `QuNaEr/Utilities/.gitkeep` | 初始基线候选 | LOW | 如果目录已有源码，是否仍需要保留。 |
| `QuNaEr/Utilities/AppModelContainerFactory.swift` | 初始基线候选 | HIGH | schema 是否覆盖全部 `@Model`。 |
| `QuNaEr/Utilities/AppTheme.swift` | 初始基线候选 | HIGH | 全局样式和货币格式入口是否稳定。 |
| `QuNaEr/Utilities/MoneyUtilities.swift` | 初始基线候选 | HIGH | 金额换算、格式化和输入解析是否稳定。 |
| `QuNaEr/Utilities/PreviewModelContainer.swift` | 初始基线候选 | MEDIUM | 预览容器是否与 schema 同步。 |
| `QuNaEr/Utilities/SampleDataFactory.swift` | 初始基线候选 | MEDIUM | 示例数据是否覆盖当前 schema。 |
| `QuNaEr/Utilities/TripModulePreviewData.swift` | 初始基线候选 | MEDIUM | 模块预览数据是否与 schema 同步。 |
| `QuNaEr/Utilities/TripStatusFormatter.swift` | 初始基线候选 | MEDIUM | 状态文案是否稳定。 |

## Views

| 文件或目录 | 建议归属 | 风险 | 需要确认的问题 |
| --- | --- | --- | --- |
| `QuNaEr/Views/Components/**` | 初始基线候选 | HIGH | 共享组件 API 是否稳定。 |
| `QuNaEr/Views/Dashboard/**` | 初始基线候选 | MEDIUM | Dashboard 是否属于初始产品范围。 |
| `QuNaEr/Views/Expenses/**` | 初始基线候选 | MEDIUM | 费用列表、表单、图表、导出是否属于初始范围。 |
| `QuNaEr/Views/Export/**` | 初始基线候选 | LOW | 当前是否只是占位目录，是否仍需要保留。 |
| `QuNaEr/Views/Map/**` | 初始基线候选 | MEDIUM | 地图展示是否属于初始范围。 |
| `QuNaEr/Views/Notes/**` | 初始基线候选 | MEDIUM | 笔记模块是否属于初始范围。 |
| `QuNaEr/Views/Photos/**` | 初始基线候选 | MEDIUM | 照片模块是否属于初始范围。 |
| `QuNaEr/Views/Places/PlaceFormView.swift` | 待确认 | HIGH | 地点搜索、地图链接导入和来源字段是否保留。 |
| `QuNaEr/Views/Places/PlaceDetailView.swift` | 初始基线候选 | MEDIUM | 是否需要展示来源字段。 |
| `QuNaEr/Views/Places/PlacesListView.swift` | 初始基线候选 | MEDIUM | 分类过滤是否与 `TripPlaceCategory` 同步。 |
| `QuNaEr/Views/Settings/**` | 初始基线候选 | LOW | 设置项是否属于初始范围。 |
| `QuNaEr/Views/Trips/**` | 初始基线候选 | MEDIUM | 旅行列表和表单是否属于初始范围。 |

## Resources / Tests

| 文件 | 建议归属 | 风险 | 需要确认的问题 |
| --- | --- | --- | --- |
| `QuNaEr/Resources/Assets.xcassets/Contents.json` | 初始基线候选 | HIGH | 资源结构是否有效。 |
| `QuNaEr/Resources/Assets.xcassets/AccentColor.colorset/Contents.json` | 初始基线候选 | HIGH | accent color 是否为当前设计基线。 |
| `QuNaErTests/MVPFoundationTests.swift` | 初始基线候选 | HIGH | 是否覆盖 Money、CSV、ExpenseCategory 的当前公共契约。 |
| `QuNaErTests/TripStatusTests.swift` | 初始基线候选 | HIGH | 是否覆盖 Trip status 当前公共契约。 |

## 当前待确认功能变更

以下内容看起来像功能增量，必须由对应整合 Agent 明确“进入初始基线”或“移出后续分支”：

- `TripPlace` 的 `sourceURL`、`sourceProvider`、`coordinateSource`。
- `PlaceSearchSelection` 的来源字段契约。
- `MapLinkParser.importPlace(from:)`。
- `PlaceFormView` 的地点搜索、地图链接导入、来源字段保存逻辑。
- `TripPlaceCategory.iconName` 和 `sortOrder`。

## 初始提交前最低检查

```sh
bash Scripts/audit_agent_registry.sh
xcodebuild -list -project QuNaEr.xcodeproj
git diff --check
plutil -lint QuNaEr.xcodeproj/project.pbxproj
jq empty QuNaEr/Resources/Assets.xcassets/Contents.json QuNaEr/Resources/Assets.xcassets/AccentColor.colorset/Contents.json
```

有可用 simulator 时，还必须运行：

```sh
xcodebuild -project QuNaEr.xcodeproj -scheme QuNaEr -destination 'platform=iOS Simulator,name=iPhone 17' test
```
