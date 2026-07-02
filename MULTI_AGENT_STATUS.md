# 多 Agent 当前协作台账

更新时间：2026-07-03

## 当前主线状态

- Git 状态：`main` 尚无初始提交，所有项目文件仍是未跟踪文件。
- 当前准入结论：冻结 `main`，禁止继续功能开发，先完成基线确认、变更登记和初始提交。
- 当前编译状态：通过，`QuNaEr` scheme 的 simulator build 成功。
- 当前测试状态：通过，当前 test suite 为 11 passed / 0 failed / 0 skipped。
- 当前准入检查：`xcodebuild -list -project QuNaEr.xcodeproj`、`git diff --check`、`plutil -lint QuNaEr.xcodeproj/project.pbxproj`、资产 JSON `jq empty` 均通过。
- 当前任务看板：`ACTIVE_AGENT_TASKS.md` 已建立，用于记录活跃 Agent、文件占用和冲突状态。
- 当前 diff 审查：`AGENT_DIFF_REVIEW_PROTOCOL.md` 已建立，用于判定 Agent 变更说明、diff、patch 和完成审查的影响面。
- 当前提交协议：`AGENT_SUBMISSION_PROTOCOL.md` 已建立，用于判定开工登记和完成审查是否有效；`bash Scripts/audit_agent_registry.sh` 已接入 `START-*` / `REVIEW-*` 结构校验。
- 当前同步通知：`AGENT_SYNC_NOTIFICATIONS.md` 已建立，用于记录需要其他 Agent 重新同步、等待、只读或调整实现的通知。
- 当前架构边界：`ARCHITECTURE_GUARDRAILS.md` 已建立，用于记录原生 iOS / SwiftUI / SwiftData 架构事实、层级边界和禁止偏离项。
- 当前登记入口：`AGENT_CHANGE_REGISTRY.md` 已建立，用于收集开工登记和完成审查。
- 当前基线清单：`BASELINE_CANDIDATE_MANIFEST.md` 已建立，用于 `REG-001` 初始工程基线确认。
- 当前分支策略：`BRANCH_STRATEGY.md` 已建立，用于约束 `main`、Agent 分支、整合分支和同步规则。
- 当前冲突处理：`CONFLICT_RESOLUTION_PLAYBOOK.md` 已建立，用于判断合理协作、潜在冲突、高风险冲突和 BLOCKING 冲突。
- 当前协调决策：`CURRENT_COORDINATION_DECISIONS.md` 已建立，用于记录当前冲突热点的先改者、等待者、只读范围和最终整合者。
- 当前合并准入：`MERGE_GATE_CHECKLIST.md` 已建立，用于判断可以合并、暂缓合并、需要同步、需要整合或需要补测试。
- 当前依赖矩阵：`MODULE_DEPENDENCY_MAP.md` 已建立，用于记录 SwiftUI / SwiftData / MapKit 模块依赖和冲突规则。
- 当前公共契约：`PUBLIC_INTERFACE_CONTRACTS.md` 已建立，用于记录 SwiftData schema、公共类型、服务签名、隐式依赖和测试缺口。
- 当前协作审计：`bash Scripts/audit_agent_registry.sh` 已建立；当前预期失败，因为初始基线和登记仍缺失。最近一次结果为 7 个 BLOCKING、0 个 WARN，并已列出具体缺失登记项、未指定负责人的冻结区域、84 个受保护文件变更和 7 个未 ACK 同步通知；脚本会检查未跟踪文件是否被 `BASELINE_CANDIDATE_MANIFEST.md` 覆盖，阻断 Web / Node / Prisma / 后端架构漂移，检查分支命名和 `main` 直接变更，并校验登记台账模板、完成审查模板、测试命令和结果、架构边界字段、REVIEW 与 SYNC 的关联、REVIEW 实际文件与 START 预计范围的一致性、ACKED 同步通知的确认人/时间/动作/证据、活跃任务表、任务看板精确/父子路径/glob 重叠占用、FROZEN 区域覆盖占用、ACCEPTED START 与任务看板行及占用范围一致性、任务看板与 START 登记一致性和合并 gate 关键字段。

## 当前阻塞项

### BLOCKING-002：缺少初始基线提交

当前文件状态：

- `main` 尚无任何提交。
- 所有项目文件、文档、测试和工程文件仍处于未跟踪状态。
- 审计脚本当前识别出 84 个受保护文件变更，集中在 `.gitignore`、Xcode 工程、`QuNaEr/**` 全部 App 源码和资源、测试、架构边界清单、同步通知台账、当前协调决策、diff 审查协议、提交协议、公共契约和协作治理文件。
- 无法区分初始工程、文档补充、测试补充和功能变更来源。

处理要求：

- 暂停新功能开发。
- 确认当前源码、`README.md`、`AGENTS.md`、`MULTI_AGENT_STATUS.md` 和测试文件是否都属于初始基线。
- 确认 `ACTIVE_AGENT_TASKS.md` 是否属于初始基线的协作治理文件。
- 确认 `AGENT_DIFF_REVIEW_PROTOCOL.md` 是否属于初始基线的 Agent diff 审查协议。
- 确认 `AGENT_CHANGE_REGISTRY.md` 是否属于初始基线的协作治理文件。
- 确认 `AGENT_SUBMISSION_PROTOCOL.md` 是否属于初始基线的 Agent 提交流程协议。
- 确认 `ARCHITECTURE_GUARDRAILS.md` 是否属于初始基线的架构边界文件。
- 确认 `BASELINE_CANDIDATE_MANIFEST.md` 是否属于初始基线的协作治理文件。
- 确认 `BRANCH_STRATEGY.md` 是否属于初始基线的协作治理文件。
- 确认 `CONFLICT_RESOLUTION_PLAYBOOK.md` 是否属于初始基线的协作治理文件。
- 确认 `CURRENT_COORDINATION_DECISIONS.md` 是否属于初始基线的当前协调决策文件。
- 确认 `MERGE_GATE_CHECKLIST.md` 是否属于初始基线的协作治理文件。
- 确认 `MODULE_DEPENDENCY_MAP.md` 是否属于初始基线的协作治理文件。
- 确认 `PUBLIC_INTERFACE_CONTRACTS.md` 是否属于初始基线的公共接口契约文件。
- 确认 `Scripts/audit_agent_registry.sh` 是否属于初始基线的协作治理脚本。
- 基线确认后，创建一次初始提交。
- 初始提交之后，每个 Agent 必须从该提交创建独立任务分支。

### BLOCKING-003：TripPlace schema 与地点搜索实现未登记未审查

当前文件状态：

- `QuNaEr/Models/Categories.swift` 为 `TripPlaceCategory` 新增了 `iconName`、`sortOrder` 公共属性。
- `QuNaEr/Models/TripPlace.swift` 新增了 `sourceURL`、`sourceProvider`、`coordinateSource` 三个 SwiftData 字段。
- `QuNaEr/ViewModels/PlaceSearchViewModel.swift` 当前存在，并定义了 `PlaceSearchSelection.sourceURL`、`sourceProvider`、`coordinateSource`。
- `QuNaEr/Services/MapLinkParser.swift` 当前存在，并依赖 `PlaceSearchSelection`。
- `QuNaEr.xcodeproj/project.pbxproj` 当前已把 `PlaceSearchViewModel.swift` 和 `MapLinkParser.swift` 加入 app target。
- `QuNaEr/Views/Places/PlaceFormView.swift` 当前引用 `PlaceSearchViewModel`、`PlaceSearchSelection`、`PlaceSearchSuggestion`、`MapLinkParser`，并读写 `sourceURL`、`sourceProvider`、`coordinateSource`。

当前验证结果：

- `build_sim` 通过。
- `test_sim` 通过，11 passed / 0 failed / 0 skipped。
- `xcodebuild -list -project QuNaEr.xcodeproj` 通过，当前 targets 为 `QuNaEr`、`QuNaErTests`，scheme 为 `QuNaEr`。
- `git diff --check`、`plutil -lint QuNaEr.xcodeproj/project.pbxproj`、资产 JSON `jq empty` 均通过。
- `QuNaEr/Views/Places/PlaceFormView.swift` 当前已包含 `PlaceCategoryGrid`，上一次 `cannot find 'PlaceCategoryGrid' in scope` 编译阻塞已解除。
- 上一轮中间状态曾出现 `missingNameMessage`、`Field.sourceURL`、`nonNameValidationMessages` 缺失；当前这些符号已存在。
- 历史中间状态曾出现 `PlaceSearchViewModel` / `MapLinkParser` 未加入 target 的错误，以及 `MapLinkParser.swift:94 extraneous argument label 'in:' in call`。
- 编译和测试通过只解除技术阻塞，不解除登记、审查和初始基线阻塞。

处理要求：

- 冻结 `QuNaEr/Models/TripPlace.swift`、`QuNaEr/ViewModels/**`、`QuNaEr/Services/MapLinkParser.swift`、`QuNaEr/Views/Places/PlaceFormView.swift`、`QuNaEr.xcodeproj/project.pbxproj`。
- 指定一个整合 Agent 决定地点来源字段、地点搜索和地图链接导入是否进入当前基线。
- 如果保留新增字段和地点搜索/地图链接导入，必须补齐表单写入/编辑保留逻辑、预览数据、测试和迁移说明。
- 如果不保留该功能，必须回退 `TripPlace` 中的三个字段，清理 `PlaceFormView.swift` 中的地点搜索/地图链接引用，并删除或移出未接入文件。

## 已解除阻塞项

### RESOLVED-001：地点搜索 ViewModel 缺失导致编译失败

历史错误：

```text
QuNaEr/Views/Places/PlaceFormView.swift:17 cannot find 'PlaceSearchViewModel' in scope
QuNaEr/Views/Places/PlaceFormView.swift:19 cannot find type 'PlaceSearchSelection' in scope
QuNaEr/Views/Places/PlaceFormView.swift:353 cannot find type 'PlaceSearchSuggestion' in scope
```

当前状态：

- 该历史编译错误已解除。
- `PlaceSearchViewModel.swift` 目前已重新加入 app target。
- 相关功能仍归入 `BLOCKING-003`，在登记和完成审查补齐前不得合并。

## 未登记变更

以下变更缺少开工登记和完成审查：

- `README.md`
- `AGENTS.md`
- `ACTIVE_AGENT_TASKS.md`
- `AGENT_DIFF_REVIEW_PROTOCOL.md`
- `AGENT_SUBMISSION_PROTOCOL.md`
- `AGENT_SYNC_NOTIFICATIONS.md`
- `ARCHITECTURE_GUARDRAILS.md`
- `AGENT_CHANGE_REGISTRY.md`
- `BASELINE_CANDIDATE_MANIFEST.md`
- `BRANCH_STRATEGY.md`
- `CONFLICT_RESOLUTION_PLAYBOOK.md`
- `CURRENT_COORDINATION_DECISIONS.md`
- `MERGE_GATE_CHECKLIST.md`
- `MULTI_AGENT_STATUS.md`
- `MODULE_DEPENDENCY_MAP.md`
- `PUBLIC_INTERFACE_CONTRACTS.md`
- `Scripts/audit_agent_registry.sh`
- `QuNaErTests/MVPFoundationTests.swift`
- `QuNaEr.xcodeproj/project.pbxproj`
- `QuNaEr/Models/Categories.swift`
- `QuNaEr/Models/TripPlace.swift`
- `QuNaEr/Services/MapLinkParser.swift`
- `QuNaEr/Views/Places/PlaceFormView.swift`
- `QuNaEr/ViewModels/PlaceSearchViewModel.swift`

在登记补齐前，以上变更不得合并。

## 当前锁定区域

- `ACTIVE_AGENT_TASKS.md`：活跃任务看板，只允许追加或更新真实任务状态，不允许删除历史占用。
- `AGENT_DIFF_REVIEW_PROTOCOL.md`：Agent diff 审查协议，只允许追加更严格审查规则，不允许降低影响分析要求。
- `AGENT_SUBMISSION_PROTOCOL.md`：Agent 提交流程协议，只允许追加更严格协议，不允许降低登记和审查要求。
- `AGENT_SYNC_NOTIFICATIONS.md`：Agent 同步通知台账，只允许追加、确认或阻塞通知，不允许删除未确认通知。
- `ARCHITECTURE_GUARDRAILS.md`：架构边界与偏离检查清单，只允许追加更严格架构约束，不允许放宽当前原生 iOS / SwiftUI / SwiftData 架构要求。
- `AGENT_CHANGE_REGISTRY.md`：协作登记入口，后续只允许追加登记或审查提交，不允许删除历史条目。
- `BASELINE_CANDIDATE_MANIFEST.md`：初始基线候选清单，只允许根据当前 Git 状态扩展，不允许删除待确认项。
- `BRANCH_STRATEGY.md`：分支策略，只允许追加更严格策略，不允许放宽 main 保护。
- `CONFLICT_RESOLUTION_PLAYBOOK.md`：冲突处理手册，只允许追加更严格裁决规则，不允许放宽冲突处理。
- `CURRENT_COORDINATION_DECISIONS.md`：当前协调决策清单，只允许追加更具体裁决，不允许放宽等待、只读或冻结要求。
- `MERGE_GATE_CHECKLIST.md`：合并准入清单，只允许追加更严格 gate，不允许降低准入要求。
- `MODULE_DEPENDENCY_MAP.md`：模块依赖与冲突矩阵，只允许根据当前代码证据扩展，不允许删除既有冲突规则。
- `PUBLIC_INTERFACE_CONTRACTS.md`：公共接口契约清单，只允许根据当前代码证据扩展，不允许删除既有契约约束。
- `Scripts/audit_agent_registry.sh`：协作准入审计脚本，只允许扩展检查项，不允许降低现有阻塞判定。
- `QuNaEr.xcodeproj/project.pbxproj`：高冲突工程文件，冻结。
- `QuNaEr/Models/Categories.swift`：公共分类枚举新增展示/排序属性，冻结。
- `QuNaEr/Models/TripPlace.swift`：SwiftData schema 已新增字段，冻结。
- `QuNaEr/Services/MapLinkParser.swift`：地图链接解析依赖地点搜索选择类型，冻结。
- `QuNaEr/Views/Places/PlaceFormView.swift`：地点表单近期反复变动，冻结至登记补齐。
- `QuNaEr/ViewModels/**`：地点搜索 ViewModel 曾短暂出现并被移除，冻结至登记补齐。
- `QuNaErTests/**`：新增测试已接入 test target，需确认责任人。
- `README.md`：MVP 范围说明，需确认是否属于初始基线。

## 允许并行的低风险区域

在初始基线提交完成之前，不建议开启任何并行开发。

初始基线完成后，以下类型任务可低风险并行，但仍需登记：

- 仅修改单个 feature 目录下的局部 UI 文案。
- 仅新增不进入 target 的设计文档。
- 仅补充与当前任务文件直接对应的测试，且不修改 `project.pbxproj`。

## 下一步准入指令

1. 暂停所有新功能开发。
2. 先处理 `BLOCKING-003`，完成地点来源字段、地点搜索和地图链接导入的登记、审查、补测或回退决策。
3. 在 `AGENT_CHANGE_REGISTRY.md` 中补齐 `REG-001` 至 `REG-005` 的责任 Agent 登记。
4. 补齐未登记变更的责任 Agent、任务说明和完成审查。
5. 按 `BASELINE_CANDIDATE_MANIFEST.md` 确认 `README.md`、`AGENTS.md`、测试文件和当前源码是否全部属于初始基线。
6. 建立初始基线提交。
7. 后续 Agent 从该提交创建独立分支，并按 `AGENTS.md` 登记。
