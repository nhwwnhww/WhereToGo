# 分支策略

更新时间：2026-07-03

本文件定义多 Agent 协作的分支规则。任何 Agent 在开始工作前，必须先确认当前阶段和允许使用的分支类型。

## 当前阶段

当前阶段：初始基线未建立。

当前限制：

- 禁止直接在 `main` 上继续功能开发。
- 禁止创建功能分支并开始实现新功能。
- 只允许进行基线确认、登记补齐、完成审查补齐、协作治理、构建测试验证和初始提交准备。
- 当前所有未跟踪文件必须先由基线负责人按 `BASELINE_CANDIDATE_MANIFEST.md` 确认归属。
- 后续所有 Agent 开工登记和完成审查必须按 `AGENT_SUBMISSION_PROTOCOL.md` 判定有效。
- 后续所有 Agent diff、patch、PR 摘要和完成审查必须按 `AGENT_DIFF_REVIEW_PROTOCOL.md` 做影响分析。
- 后续所有架构或技术栈变更必须按 `ARCHITECTURE_GUARDRAILS.md` 判定是否偏离当前原生 iOS 架构。
- 后续所有命中当前冲突热点的任务必须按 `CURRENT_COORDINATION_DECISIONS.md` 执行先后顺序和只读等待。

## 分支类型

| 分支类型 | 命名格式 | 何时使用 | 合并目标 |
| --- | --- | --- | --- |
| 主分支 | `main` | 只保存已通过 gate 的稳定基线和已整合变更 | 不适用 |
| Agent 功能分支 | `codex/<agent-name>/<short-task>` | 初始基线提交后，每个 Agent 独立开发非冻结区域任务 | `main` 或整合分支 |
| 整合分支 | `codex/integration/<area>` | 多个 Agent 修改公共区域、冻结区、schema、工程文件或共享接口时 | `main` |
| 修复分支 | `codex/fix/<issue>` | 修复已经验证的构建、测试或合并阻塞 | `main` 或整合分支 |
| 审计分支 | `codex/audit/<scope>` | 只改协作治理、监控脚本、文档和审计材料 | `main` |

## main 规则

- `main` 不允许直接进行功能开发。
- `main` 只能接受通过 `MERGE_GATE_CHECKLIST.md` 的变更。
- `main` 上任何公共接口、schema、工程文件、共享组件或测试 target 的变更，必须先有登记和完成审查。
- 当前 `main` 尚无初始提交，因此所有 Agent 必须只读等待，除非任务是协作治理或基线准备。
- 初始基线建立后，`bash Scripts/audit_agent_registry.sh` 会阻断 `main` 上的直接未提交变更。

## 初始基线流程

1. 基线负责人按 `BASELINE_CANDIDATE_MANIFEST.md` 确认当前文件归属。
2. 所有待确认功能变更必须被标记为“进入初始基线”或“移出后续分支”。
3. `AGENT_CHANGE_REGISTRY.md` 中 `REG-001` 必须完成。
4. `REG-002` 至 `REG-005` 必须至少明确负责人和处理策略。
5. 运行 `bash Scripts/audit_agent_registry.sh`，除“尚无初始提交”外不得有其他 BLOCKING。
6. 运行 `MERGE_GATE_CHECKLIST.md` 中 Gate 5 的验证命令。
7. 创建初始提交。

## Agent 功能分支规则

初始基线完成后，每个 Agent 必须：

- 从最新 `main` 创建独立分支。
- 使用 `codex/<agent-name>/<short-task>` 命名。
- 不允许使用脱离 `BRANCH_STRATEGY.md` 的任意分支名；审计脚本只接受 `main` 和 `codex/*` 分支。
- 开工前在 `AGENT_CHANGE_REGISTRY.md` 提交完整登记。
- 登记必须符合 `AGENT_SUBMISSION_PROTOCOL.md`，否则不得开始修改。
- 只修改登记中的文件范围。
- 如果发现需要新增公共文件或修改冻结区，必须暂停并请求整合。
- 完成后提交完成审查和测试结果。
- 完成审查必须符合 `AGENT_SUBMISSION_PROTOCOL.md`，否则不得解除文件占用或合并。
- 完成审查必须通过 `AGENT_DIFF_REVIEW_PROTOCOL.md` 的 diff 审查，否则不得合并。

## 整合分支规则

以下情况必须使用整合分支：

- 多个 Agent 修改 `QuNaEr.xcodeproj/project.pbxproj`。
- 多个 Agent 修改 `QuNaEr/Models/**` 或 `AppModelContainerFactory.swift`。
- 多个 Agent 修改 `PlaceSearchSelection`、`MapLinkParser`、`PlaceFormView`。
- 修改 SwiftData schema、公共 enum raw value、共享组件 API 或全局主题。
- 引入新技术栈、后端、远程服务、新持久化方式或其他架构偏离。
- 修改 `PUBLIC_INTERFACE_CONTRACTS.md` 中列出的公共字段、类型、服务签名、错误类型或隐式依赖。
- 移动目录、重命名文件或改 target membership。

整合分支要求：

- 指定一个整合 Agent 负责最终合并。
- 其他 Agent 对冻结区只读等待。
- 当前已知冲突热点按 `CURRENT_COORDINATION_DECISIONS.md` 指定先改者、等待者和最终整合者。
- 冲突裁决必须遵守 `CONFLICT_RESOLUTION_PLAYBOOK.md`。
- 整合 Agent 必须在完成审查中列出所有被同步影响的 Agent。

## 同步规则

- 功能分支开始前必须基于最新 `main`。
- 合并前必须同步最新 `main`，并重新运行相关检查。
- 合并前必须确认当前分支符合本文件命名规则；不符合时合并建议为“需要先同步 main”或“暂缓合并”。
- 如果 `main` 中公共接口、schema 或工程文件变化，依赖旧接口的 Agent 必须暂停并重新同步。
- 如果 `PUBLIC_INTERFACE_CONTRACTS.md` 变化，所有依赖相关字段、类型、服务签名或测试缺口的 Agent 必须暂停并重新确认登记范围。
- 需要其他 Agent 重新同步时，必须在 `AGENT_SYNC_NOTIFICATIONS.md` 追加通知记录。
- 不允许把未登记的冲突解决直接混入功能提交。
- 不允许把不符合 `AGENT_SUBMISSION_PROTOCOL.md` 的登记或审查视为有效提交。
- 不允许绕过 `AGENT_DIFF_REVIEW_PROTOCOL.md` 直接接受 diff、patch 或 PR 摘要。
- 不允许绕过 `ARCHITECTURE_GUARDRAILS.md` 引入 Web/PWA/后端/新持久化等架构变更。
- 不允许绕过 `CURRENT_COORDINATION_DECISIONS.md` 私自调整当前已知冲突热点的先后顺序。

## 禁止事项

- 禁止多个 Agent 并行手工编辑 `project.pbxproj`。
- 禁止在无登记状态下修改 `TripPlace`、`PlaceSearchSelection`、`MapLinkParser`、`PlaceFormView`。
- 禁止在无公共接口整合 Agent 审查时修改 `PUBLIC_INTERFACE_CONTRACTS.md` 中已有契约。
- 禁止在测试失败或审计脚本存在 BLOCKING 时合并。
- 禁止降低 `Scripts/audit_agent_registry.sh`、`MERGE_GATE_CHECKLIST.md` 或 `MODULE_DEPENDENCY_MAP.md` 的准入要求。
- 禁止绕过 `CONFLICT_RESOLUTION_PLAYBOOK.md` 私自处理公共区域冲突。
- 禁止把后续功能变更伪装成初始基线。
