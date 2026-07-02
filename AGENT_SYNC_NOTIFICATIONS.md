# Agent 同步通知台账

更新时间：2026-07-03

本文件记录需要其他 Agent 重新同步、等待、只读或调整实现的通知。任何 Agent 修改公共接口、SwiftData schema、Xcode target、共享组件、全局配置、协作治理规则或当前协调裁决时，必须在完成审查中说明同步对象，并在本文件追加通知记录。

## 当前通知状态

- 当前无已 ACKED 的同步通知。
- 当前 `main` 尚无初始提交，所有业务 Agent 默认只读等待。
- 当前已有全局通知：在 `REG-001` 初始基线完成前，不允许业务功能 Agent 开工。

## 必须记录通知的场景

以下情况必须追加通知：

- 修改 SwiftData `@Model` 字段、关系、默认值、唯一约束或 enum raw value。
- 修改 `AppModelContainerFactory.schema`。
- 修改 `QuNaEr.xcodeproj/project.pbxproj` target membership。
- 修改 `PlaceSearchSelection`、`MapLinkParser`、`TripPlaceCategory`、`ExpenseCategory` 或其他公共类型。
- 修改 `PUBLIC_INTERFACE_CONTRACTS.md` 中列出的服务签名、错误类型、CSV 格式、图片存储路径或隐式依赖。
- 修改共享组件、全局主题、App 入口、资源或测试 target。
- 移动、重命名或删除文件。
- 修改 `ARCHITECTURE_GUARDRAILS.md`，或引入 Web/PWA、后端、远程服务、新持久化方式、目录职责变化等架构边界影响。
- 修改 `AGENT_DIFF_REVIEW_PROTOCOL.md`、`AGENT_SUBMISSION_PROTOCOL.md`、`CURRENT_COORDINATION_DECISIONS.md`、`MERGE_GATE_CHECKLIST.md` 或其他协作治理规则。
- 完成审查中 `是否需要其他 Agent 重新同步` 不为“否”。

## 通知记录模板

```text
### SYNC-YYYYMMDD-<source-agent>-<short-topic>

- 状态：PENDING / SENT / ACKED / BLOCKED
- 来源 Agent：
- 触发登记 / 审查：
- 触发文件：
- 变更类型：schema / 公共接口 / 服务契约 / target / 共享组件 / 治理规则 / 目录结构 / 测试
- 必须通知的 Agent：
- 必须通知的模块：
- 必须同步的信息：
- 需要对方执行的动作：
- 截止条件：
- 未确认前的合并建议：
- ACK 确认 Agent：
- ACK 确认时间：
- ACK 确认动作：
- ACK 证据：
```

## 有效性要求

- `状态` 必须是 PENDING、SENT、ACKED 或 BLOCKED。
- `必须通知的 Agent` 不能只写“相关 Agent”，必须列出具体 Agent；如果未知，写“待指定”，并将状态设为 BLOCKED。
- `必须同步的信息` 必须列出具体接口、字段、文件、契约或构建配置。
- `需要对方执行的动作` 必须明确是重新拉取、重写、补测、等待、只读、回退还是确认。
- `未确认前的合并建议` 必须是“暂缓合并”“需要先同步 main”“需要先解决冲突”或“需要指定一个 Agent 统一整合”之一。
- `状态` 为 ACKED 时，必须填写 `ACK 确认 Agent`、`ACK 确认时间`、`ACK 确认动作` 和 `ACK 证据`；不得写“无”“未确认”“待定”或“N/A”。

## 脚本校验范围

`bash Scripts/audit_agent_registry.sh` 会对本文件中的 `SYNC-*` 条目执行结构校验。

当前脚本会检查：

- `SYNC-*` 条目是否包含全部必填字段。
- `状态` 是否为 `PENDING`、`SENT`、`ACKED` 或 `BLOCKED`。
- `必须通知的 Agent` 是否列出具体 Agent。
- `必须通知的 Agent` 包含“待指定”时，状态是否为 `BLOCKED`。
- `未确认前的合并建议` 是否为允许的合并建议之一。
- `状态` 为 ACKED 时是否包含具体 ACK 确认 Agent、确认时间、确认动作和证据。
- 是否仍存在非 ACKED 的 `SYNC-*` 通知；存在时合并保持 BLOCKING。
- 字段值是否使用“相关 Agent”“相关模块”“相关文件”“若干模块”“看情况”“无影响”等无证据占位表达。
- `REVIEW-*` 声明需要其他 Agent 重新同步或修改公共接口 / 类型 / API / 数据库 / 依赖 / 公共契约时，是否存在 `触发登记 / 审查` 指向该 `REVIEW-*` 的 `SYNC-*` 通知。
- `ACTIVE_AGENT_TASKS.md` 的非 DONE 任务是否存在精确路径、父子路径、`/**` 或 `/*` glob 重叠占用，或占用被 FROZEN 区域覆盖的文件 / 模块。
- 已 ACCEPTED 的非监控 `START-*` 是否存在任务看板行，且任务看板占用项是否与 `START-*` 登记占用范围一致。
- `REVIEW-*` 的实际修改、新增、删除文件是否被对应 ACCEPTED `START-*` 的预计范围或占用范围覆盖。

## 当前全局通知

### SYNC-20260703-monitor-baseline-freeze

- 状态：PENDING
- 来源 Agent：多 Agent 协作监控者
- 触发登记 / 审查：`REG-001`
- 触发文件：全仓库当前未跟踪文件
- 变更类型：治理规则
- 必须通知的 Agent：所有业务功能 Agent、Schema 整合 Agent、地点模块整合 Agent、分类/API 整合 Agent、工程/测试整合 Agent
- 必须通知的模块：`QuNaEr/**`、`QuNaErTests/**`、`QuNaEr.xcodeproj/project.pbxproj`
- 必须同步的信息：`main` 尚无初始提交，`REG-001` 至 `REG-005` 缺失，冻结区仍无负责人。
- 需要对方执行的动作：保持只读等待；不要修改业务源码；先补登记和负责人。
- 截止条件：`REG-001` 完成，初始基线提交建立，`bash Scripts/audit_agent_registry.sh` 不再因基线和登记缺失失败。
- 未确认前的合并建议：暂缓合并

### SYNC-20260703-monitor-architecture-guardrails

- 状态：PENDING
- 来源 Agent：多 Agent 协作监控者
- 触发登记 / 审查：`DEC-007`
- 触发文件：`ARCHITECTURE_GUARDRAILS.md`、`AGENT_CHANGE_REGISTRY.md`、`AGENT_SUBMISSION_PROTOCOL.md`、`AGENT_DIFF_REVIEW_PROTOCOL.md`、`MERGE_GATE_CHECKLIST.md`、`Scripts/audit_agent_registry.sh`
- 变更类型：治理规则
- 必须通知的 Agent：所有业务功能 Agent、Schema 整合 Agent、地点模块整合 Agent、分类/API 整合 Agent、工程/测试整合 Agent
- 必须通知的模块：`QuNaEr/**`、`QuNaErTests/**`、`QuNaEr.xcodeproj/project.pbxproj`、协作治理文件
- 必须同步的信息：开工登记必须声明是否涉及 `PUBLIC_INTERFACE_CONTRACTS.md` 中的契约、`ARCHITECTURE_GUARDRAILS.md` 中的架构边界、冻结区、文件占用和计划测试；完成审查必须声明是否保持当前 SwiftUI + SwiftData 原生 iOS 架构、修改的公共契约章节和文件占用解除建议。
- 需要对方执行的动作：重新同步治理文件；涉及技术栈、后端、远程服务、新持久化方式、目录职责或层级边界的任务先补登记并等待监控者审查。
- 截止条件：所有后续 START/REVIEW 提交包含架构边界字段，且 `bash Scripts/audit_agent_registry.sh` 通过结构校验或只因已知基线缺失失败。
- 未确认前的合并建议：暂缓合并

### SYNC-20260703-monitor-review-sync-linkage

- 状态：PENDING
- 来源 Agent：多 Agent 协作监控者
- 触发登记 / 审查：`AGENT_SUBMISSION_PROTOCOL.md` / `MERGE_GATE_CHECKLIST.md`
- 触发文件：`Scripts/audit_agent_registry.sh`、`AGENT_SUBMISSION_PROTOCOL.md`、`AGENT_SYNC_NOTIFICATIONS.md`、`MERGE_GATE_CHECKLIST.md`、`MULTI_AGENT_STATUS.md`
- 变更类型：治理规则
- 必须通知的 Agent：所有业务功能 Agent、Schema 整合 Agent、地点模块整合 Agent、分类/API 整合 Agent、工程/测试整合 Agent
- 必须通知的模块：`AGENT_CHANGE_REGISTRY.md`、`AGENT_SYNC_NOTIFICATIONS.md`、`PUBLIC_INTERFACE_CONTRACTS.md`、`QuNaEr/**`、`QuNaErTests/**`、`QuNaEr.xcodeproj/project.pbxproj`
- 必须同步的信息：完成审查如果声明需要重新同步，或修改公共接口、类型定义、API 契约、数据库结构、依赖项、公共契约章节，必须追加 `触发登记 / 审查` 指向该 `REVIEW-*` 的 `SYNC-*` 记录；否则审计脚本会阻断。
- 需要对方执行的动作：重新同步治理文件；提交完成审查前同时准备对应同步通知；不要把公共契约变更声明为不需要同步。
- 截止条件：后续包含公共契约、schema、API、依赖或同步需求的 `REVIEW-*` 都有对应 `SYNC-*` 记录，且 `bash Scripts/audit_agent_registry.sh` 不再因 REVIEW/SYNC 关联失败而阻断。
- 未确认前的合并建议：暂缓合并

### SYNC-20260703-monitor-occupancy-overlap

- 状态：PENDING
- 来源 Agent：多 Agent 协作监控者
- 触发登记 / 审查：`ACTIVE_AGENT_TASKS.md` / `AGENT_SUBMISSION_PROTOCOL.md`
- 触发文件：`Scripts/audit_agent_registry.sh`、`ACTIVE_AGENT_TASKS.md`、`AGENT_SUBMISSION_PROTOCOL.md`、`CONFLICT_RESOLUTION_PLAYBOOK.md`、`AGENT_SYNC_NOTIFICATIONS.md`、`MULTI_AGENT_STATUS.md`
- 变更类型：治理规则
- 必须通知的 Agent：所有业务功能 Agent、Schema 整合 Agent、地点模块整合 Agent、分类/API 整合 Agent、工程/测试整合 Agent
- 必须通知的模块：`ACTIVE_AGENT_TASKS.md`、`AGENT_CHANGE_REGISTRY.md`、`QuNaEr/**`、`QuNaErTests/**`、`QuNaEr.xcodeproj/project.pbxproj`
- 必须同步的信息：任务占用不再只按精确字符串判断；`目录/**` 覆盖全部子文件，`目录/*` 覆盖单层子文件，父子路径和 glob 重叠都会被视为占用冲突或 FROZEN 越权。
- 需要对方执行的动作：重新同步治理文件；开工登记和任务看板占用项必须写具体文件或明确 glob；如果命中已有父级 glob 或 FROZEN 区域，保持只读等待。
- 截止条件：后续 `ACTIVE_AGENT_TASKS.md` 不存在重叠占用，且 `bash Scripts/audit_agent_registry.sh` 不再因 occupancy overlap 阻断。
- 未确认前的合并建议：暂缓合并

### SYNC-20260703-monitor-start-task-board-linkage

- 状态：PENDING
- 来源 Agent：多 Agent 协作监控者
- 触发登记 / 审查：`AGENT_SUBMISSION_PROTOCOL.md` / `ACTIVE_AGENT_TASKS.md`
- 触发文件：`Scripts/audit_agent_registry.sh`、`ACTIVE_AGENT_TASKS.md`、`AGENT_SUBMISSION_PROTOCOL.md`、`MERGE_GATE_CHECKLIST.md`、`AGENT_SYNC_NOTIFICATIONS.md`、`MULTI_AGENT_STATUS.md`
- 变更类型：治理规则
- 必须通知的 Agent：所有业务功能 Agent、Schema 整合 Agent、地点模块整合 Agent、分类/API 整合 Agent、工程/测试整合 Agent
- 必须通知的模块：`AGENT_CHANGE_REGISTRY.md`、`ACTIVE_AGENT_TASKS.md`、`QuNaEr/**`、`QuNaErTests/**`、`QuNaEr.xcodeproj/project.pbxproj`
- 必须同步的信息：已 ACCEPTED 的非监控 `START-*` 必须在 `ACTIVE_AGENT_TASKS.md` 有任务行；任务看板占用项不得超出该 `START-*` 的“需要占用的文件 / 模块”，也不得遗漏已登记占用项。
- 需要对方执行的动作：重新同步治理文件；START 被 ACCEPTED 后立即同步任务看板；如需扩大占用范围，先补交范围变更登记，不得直接改任务看板扩大范围。
- 截止条件：后续 ACCEPTED START 都能在任务看板找到对应行，且 `bash Scripts/audit_agent_registry.sh` 不再因 START/task-board linkage 阻断。
- 未确认前的合并建议：暂缓合并

### SYNC-20260703-monitor-review-start-scope

- 状态：PENDING
- 来源 Agent：多 Agent 协作监控者
- 触发登记 / 审查：`AGENT_DIFF_REVIEW_PROTOCOL.md` / `AGENT_SUBMISSION_PROTOCOL.md`
- 触发文件：`Scripts/audit_agent_registry.sh`、`AGENT_SUBMISSION_PROTOCOL.md`、`AGENT_DIFF_REVIEW_PROTOCOL.md`、`MERGE_GATE_CHECKLIST.md`、`AGENT_SYNC_NOTIFICATIONS.md`、`MULTI_AGENT_STATUS.md`
- 变更类型：治理规则
- 必须通知的 Agent：所有业务功能 Agent、Schema 整合 Agent、地点模块整合 Agent、分类/API 整合 Agent、工程/测试整合 Agent
- 必须通知的模块：`AGENT_CHANGE_REGISTRY.md`、`ACTIVE_AGENT_TASKS.md`、`QuNaEr/**`、`QuNaErTests/**`、`QuNaEr.xcodeproj/project.pbxproj`
- 必须同步的信息：`REVIEW-*` 的实际修改、新增、删除文件必须分别被对应 ACCEPTED `START-*` 的预计修改、新增、删除文件或“需要占用的文件 / 模块”覆盖；超出范围会被审计脚本阻断。
- 需要对方执行的动作：提交完成审查前核对实际文件列表；如果实际范围超出 START，先补交范围变更登记并等待 ACCEPTED。
- 截止条件：后续 `REVIEW-*` 的实际文件范围都被对应 START 覆盖，且 `bash Scripts/audit_agent_registry.sh` 不再因 REVIEW scope 阻断。
- 未确认前的合并建议：暂缓合并

### SYNC-20260703-monitor-acked-evidence

- 状态：PENDING
- 来源 Agent：多 Agent 协作监控者
- 触发登记 / 审查：`AGENT_SYNC_NOTIFICATIONS.md`
- 触发文件：`Scripts/audit_agent_registry.sh`、`AGENT_SYNC_NOTIFICATIONS.md`、`MERGE_GATE_CHECKLIST.md`、`MULTI_AGENT_STATUS.md`
- 变更类型：治理规则
- 必须通知的 Agent：所有业务功能 Agent、Schema 整合 Agent、地点模块整合 Agent、分类/API 整合 Agent、工程/测试整合 Agent
- 必须通知的模块：`AGENT_SYNC_NOTIFICATIONS.md`、`AGENT_CHANGE_REGISTRY.md`、`ACTIVE_AGENT_TASKS.md`、协作治理文件
- 必须同步的信息：`SYNC-*` 只有在 `状态：ACKED` 且填写具体 `ACK 确认 Agent`、`ACK 确认时间`、`ACK 确认动作` 和 `ACK 证据` 时才算有效确认；缺少证据会被审计脚本阻断。
- 需要对方执行的动作：ACK 通知时写明确认人、确认时间、已执行动作和可审查证据；不要只把状态改成 ACKED。
- 截止条件：后续 ACKED 通知都有完整确认字段，且 `bash Scripts/audit_agent_registry.sh` 不再因 ACK evidence 阻断。
- 未确认前的合并建议：暂缓合并

## 通知判定规则

- 如果完成审查声明需要其他 Agent 重新同步，但本文件没有对应 `SYNC-*` 记录，风险等级为 HIGH。
- 如果通知涉及 schema、公共接口、target membership 或治理规则且状态不是 ACKED，合并建议为“暂缓合并”。
- 如果通知状态为 ACKED 但缺少确认 Agent、确认时间、确认动作或确认证据，视为无效 ACK，风险等级为 BLOCKING。
- 如果通知对象未知或写“待指定”，风险等级为 BLOCKING，直到指定具体 Agent。
- 如果多个通知要求不同 Agent 修改同一文件或契约，按 `CURRENT_COORDINATION_DECISIONS.md` 和 `CONFLICT_RESOLUTION_PLAYBOOK.md` 指定最终整合者。
