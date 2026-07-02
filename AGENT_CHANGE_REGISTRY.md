# Agent 变更登记台账

更新时间：2026-07-03

本文件是多 Agent 协作的执行台账。所有 Agent 在开始修改前必须登记，完成后必须提交审查信息。登记和审查必须遵守 `AGENT_SUBMISSION_PROTOCOL.md`；diff、patch、PR 摘要和完成审查必须按 `AGENT_DIFF_REVIEW_PROTOCOL.md` 接受影响分析。登记不完整时，该 Agent 不允许开始修改；完成审查不完整时，该变更不允许合并。

## 当前准入状态

- `main` 尚无初始提交，所有项目文件仍未跟踪。
- 当前禁止新功能开发。
- 当前只允许执行基线确认、变更登记补齐、完成审查补齐、协作治理、构建测试验证和初始提交准备。

## 当前冻结区域

| 区域 | 状态 | 当前负责人 | 冻结原因 | 允许动作 |
| --- | --- | --- | --- | --- |
| `QuNaEr.xcodeproj/project.pbxproj` | FROZEN | 待指定 | Xcode 工程文件高冲突，且新增 Swift 文件已接入 target | 只允许整合 Agent 统一维护 |
| `QuNaEr/Models/TripPlace.swift` | FROZEN | 待指定 | SwiftData schema 新增来源字段 | 只允许 schema 整合 Agent 审查或回退 |
| `QuNaEr/Models/Categories.swift` | FROZEN | 待指定 | 公共枚举新增展示和排序属性 | 只允许分类/API 整合 Agent 审查 |
| `QuNaEr/ViewModels/PlaceSearchViewModel.swift` | FROZEN | 待指定 | 暴露 `PlaceSearchSelection`，被服务和表单依赖 | 只允许地点搜索整合 Agent 审查 |
| `QuNaEr/Services/MapLinkParser.swift` | FROZEN | 待指定 | 依赖地点搜索选择类型和来源字段 | 只允许地图链接整合 Agent 审查 |
| `QuNaEr/Views/Places/PlaceFormView.swift` | FROZEN | 待指定 | 同时改动地点表单、搜索、地图链接导入和保存逻辑 | 只允许地点模块整合 Agent 审查 |
| `QuNaErTests/**` | FROZEN | 待指定 | 测试已接入 target，但责任人未确认 | 只允许测试整合 Agent 补齐覆盖说明 |
| `README.md` | FROZEN | 待指定 | MVP 范围说明需确认是否属于初始基线 | 只允许基线负责人确认 |
| `ARCHITECTURE_GUARDRAILS.md` | FROZEN | 多 Agent 协作监控者 | 架构边界清单影响技术栈、目录职责、层级边界和架构偏离判断 | 只允许追加更严格架构约束，不允许放宽当前架构边界 |
| `ACTIVE_AGENT_TASKS.md` | FROZEN | 多 Agent 协作监控者 | 活跃任务看板影响文件占用和冲突判断 | 只允许追加或更新真实任务状态，不允许删除历史占用 |
| `AGENT_DIFF_REVIEW_PROTOCOL.md` | FROZEN | 多 Agent 协作监控者 | Agent diff 审查协议影响变更关联度、冲突预警和测试覆盖判断 | 只允许追加更严格审查协议，不允许降低 diff 审查要求 |
| `AGENT_SUBMISSION_PROTOCOL.md` | FROZEN | 多 Agent 协作监控者 | Agent 提交流程协议影响开工登记和完成审查有效性判定 | 只允许追加更严格协议，不允许降低登记要求 |
| `AGENT_SYNC_NOTIFICATIONS.md` | FROZEN | 多 Agent 协作监控者 | Agent 同步通知台账影响重新同步、等待、只读和合并建议判断 | 只允许追加通知记录，不允许删除未确认通知 |
| `BASELINE_CANDIDATE_MANIFEST.md` | FROZEN | 多 Agent 协作监控者 | 初始基线候选清单影响 `REG-001` 判断 | 只允许根据当前 Git 状态扩展，不允许删除待确认项 |
| `BRANCH_STRATEGY.md` | FROZEN | 多 Agent 协作监控者 | 分支策略影响所有 Agent 的开工、同步和合并路径 | 只允许追加更严格策略，不允许放宽 main 保护 |
| `CONFLICT_RESOLUTION_PLAYBOOK.md` | FROZEN | 多 Agent 协作监控者 | 冲突处理手册影响任务重叠、冻结和整合裁决 | 只允许追加更严格裁决规则，不允许放宽冲突处理 |
| `CURRENT_COORDINATION_DECISIONS.md` | FROZEN | 多 Agent 协作监控者 | 当前协调决策清单影响谁先改、谁等待、谁只读和最终整合者判断 | 只允许追加更具体裁决，不允许放宽既有等待和冻结要求 |
| `MERGE_GATE_CHECKLIST.md` | FROZEN | 多 Agent 协作监控者 | 合并准入清单影响所有 Agent 的合并判断 | 只允许追加更严格 gate，不允许降低准入要求 |
| `MODULE_DEPENDENCY_MAP.md` | FROZEN | 多 Agent 协作监控者 | 模块依赖与冲突矩阵影响所有 Agent 的风险判定 | 只允许根据当前代码证据扩展，不允许删除既有冲突规则 |
| `PUBLIC_INTERFACE_CONTRACTS.md` | FROZEN | 多 Agent 协作监控者 | 公共接口契约清单影响 schema、类型、服务签名和测试缺口判断 | 只允许根据当前代码证据扩展，不允许删除既有契约约束 |
| `Scripts/audit_agent_registry.sh` | FROZEN | 多 Agent 协作监控者 | 协作准入审计脚本会影响所有 Agent 的开工和合并判断 | 只允许扩展检查项，不允许降低现有阻塞判定 |

## 待补交登记

### REG-001：初始工程基线确认

- 状态：MISSING
- 风险：BLOCKING
- 必须补交者：基线负责人
- 涉及文件：全仓库当前未跟踪文件
- 缺失信息：
  - 哪些文件属于初始工程基线。
  - 哪些文件是后续功能变更。
  - 初始提交是否包含 `AGENTS.md`、`MULTI_AGENT_STATUS.md`、`ARCHITECTURE_GUARDRAILS.md`、`ACTIVE_AGENT_TASKS.md`、`AGENT_DIFF_REVIEW_PROTOCOL.md`、`AGENT_SUBMISSION_PROTOCOL.md`、`AGENT_SYNC_NOTIFICATIONS.md`、`AGENT_CHANGE_REGISTRY.md`、`BASELINE_CANDIDATE_MANIFEST.md`、`BRANCH_STRATEGY.md`、`CONFLICT_RESOLUTION_PLAYBOOK.md`、`CURRENT_COORDINATION_DECISIONS.md`、`MERGE_GATE_CHECKLIST.md`、`MODULE_DEPENDENCY_MAP.md`、`PUBLIC_INTERFACE_CONTRACTS.md`、`README.md` 和测试。
  - 初始提交是否包含 `Scripts/audit_agent_registry.sh`。
  - 初始提交前必须运行的检查清单。

### REG-002：TripPlace 来源字段 schema 变更

- 状态：MISSING
- 风险：HIGH
- 必须补交者：schema 整合 Agent
- 涉及文件：
  - `QuNaEr/Models/TripPlace.swift`
  - `QuNaEr/Views/Places/PlaceFormView.swift`
  - `QuNaEr/Utilities/AppModelContainerFactory.swift`
  - `QuNaEr/Utilities/SampleDataFactory.swift`
  - `QuNaEr/Utilities/TripModulePreviewData.swift`
  - `QuNaErTests/**`
- 缺失信息：
  - `sourceURL`、`sourceProvider`、`coordinateSource` 是否进入当前 schema。
  - 是否需要 SwiftData 迁移说明。
  - 表单新建、编辑、保存、预览和测试是否覆盖这些字段。

### REG-003：地点搜索与地图链接导入

- 状态：MISSING
- 风险：HIGH
- 必须补交者：地点模块整合 Agent
- 涉及文件：
  - `QuNaEr/ViewModels/PlaceSearchViewModel.swift`
  - `QuNaEr/Services/MapLinkParser.swift`
  - `QuNaEr/Views/Places/PlaceFormView.swift`
  - `QuNaEr.xcodeproj/project.pbxproj`
- 缺失信息：
  - `PlaceSearchSelection` 是否为公共契约。
  - `MapLinkParser.importPlace(from:)` 的错误处理、异步行为和 MapKit 依赖是否已说明。
  - 地图链接导入与手动输入的来源字段优先级。
  - 是否需要对解析器和表单保存逻辑补测试。

### REG-004：分类枚举展示属性

- 状态：MISSING
- 风险：HIGH
- 必须补交者：分类/API 整合 Agent
- 涉及文件：
  - `QuNaEr/Models/Categories.swift`
  - `QuNaEr/Views/Places/PlaceFormView.swift`
- 缺失信息：
  - `TripPlaceCategory.iconName` 和 `sortOrder` 是否为稳定公共接口。
  - 是否影响其他地点列表、地图或统计展示。
  - 新分类或排序变更时的兼容策略。

### REG-005：测试与工程 target 接入

- 状态：MISSING
- 风险：HIGH
- 必须补交者：工程/测试整合 Agent
- 涉及文件：
  - `QuNaEr.xcodeproj/project.pbxproj`
  - `QuNaErTests/MVPFoundationTests.swift`
  - `QuNaErTests/TripStatusTests.swift`
- 缺失信息：
  - 新增或已有测试是否全部加入 `QuNaErTests` target。
  - 当前 11 个测试覆盖哪些公共契约。
  - 地点来源字段、地图链接导入和地点搜索是否仍有测试缺口。

## 开工登记模板

```text
### START-YYYYMMDD-<agent>-<short-task>

- 状态：PENDING / ACCEPTED / REJECTED / BLOCKED
- Agent 名称：
- 当前任务：
- 预计修改文件：
- 预计新增文件：
- 预计删除文件：
- 依赖的已有模块：
- 会暴露或修改的接口：
- 可能影响的其他模块：
- 是否涉及数据库 / API / 类型 / 路由 / 状态管理 / 配置：
- 是否涉及 `PUBLIC_INTERFACE_CONTRACTS.md` 中的契约：
- 是否涉及 `ARCHITECTURE_GUARDRAILS.md` 中的架构边界：
- 是否涉及冻结区：
- 是否需要其他 Agent 配合：
- 需要占用的文件 / 模块：
- 计划运行的测试：
```

## 完成审查模板

```text
### REVIEW-YYYYMMDD-<agent>-<short-task>

- 状态：PENDING / ACCEPTED / REJECTED / BLOCKED
- Agent 名称：
- 对应开工登记：
- 实际修改文件列表：
- 新增文件列表：
- 删除文件列表：
- 关键 diff 摘要：
- 修改的公共接口：
- 修改的类型定义：
- 修改的 API 契约：
- 修改的数据库结构：
- 是否保持当前架构边界：
- 修改的依赖项：
- 修改的公共契约章节：
- 已运行的测试：
- 未覆盖的风险：
- 是否需要其他 Agent 重新同步：
- 文件占用解除建议：
```

## 提交区

### 开工登记提交

当前无有效提交。

### 完成审查提交

当前无有效提交。

## 判定规则

- 所有开工登记和完成审查必须符合 `AGENT_SUBMISSION_PROTOCOL.md`。
- `START-*` 和 `REVIEW-*` 条目必须通过 `bash Scripts/audit_agent_registry.sh` 的结构校验。
- 所有 diff、patch、PR 摘要和完成审查必须按 `AGENT_DIFF_REVIEW_PROTOCOL.md` 完成影响分析。
- 需要其他 Agent 重新同步时，必须在 `AGENT_SYNC_NOTIFICATIONS.md` 追加 `SYNC-*` 记录。
- 当前已知冲突热点必须按 `CURRENT_COORDINATION_DECISIONS.md` 执行先后顺序和只读等待。
- 架构变更和技术栈变更必须符合 `ARCHITECTURE_GUARDRAILS.md`。
- 任何提交缺少模板中的字段，状态为 REJECTED。
- 任一 Agent 涉及冻结区域但没有登记，风险至少为 HIGH。
- 任一 Agent 修改 `TripPlace`、`PlaceSearchSelection`、`MapLinkParser`、`project.pbxproj` 且未同步其他依赖 Agent，风险为 BLOCKING。
- 在 `main` 建立初始提交前，任何功能开发合并建议均为暂缓合并。
