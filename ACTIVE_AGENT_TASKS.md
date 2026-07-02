# 活跃 Agent 任务看板

更新时间：2026-07-03

本文件记录当前正在工作的 Agent、任务范围、文件占用和冲突状态。所有 Agent 在开工登记被接受后，必须在本文件中新增或更新自己的任务条目。

## 当前结论

- 当前无有效活跃 Agent 任务。
- 当前 `main` 尚无初始提交，所有功能开发应保持只读等待。
- 当前只允许基线确认、登记补齐、完成审查补齐、协作治理、构建测试验证和初始提交准备。

## 当前活跃 Agent

| Agent | 任务 | 分支 | 状态 | 占用文件 / 模块 | 冲突状态 | 下一步 |
| --- | --- | --- | --- | --- | --- | --- |
| 多 Agent 协作监控者 | 协作治理与审计材料 | `main` 当前未建立基线 | ACTIVE | 协作治理文件、架构边界清单、同步通知台账、当前协调决策、diff 审查协议、提交协议、公共接口契约清单、审计脚本 | 允许，仅限治理文件 | 继续完善监控材料，不改业务源码 |

## 文件占用表

| 文件 / 模块 | 当前所有者 | 状态 | 允许动作 |
| --- | --- | --- | --- |
| `QuNaEr.xcodeproj/project.pbxproj` | 待指定工程整合 Agent | FROZEN | 只读，等待负责人 |
| `QuNaEr/Models/TripPlace.swift` | 待指定 Schema 整合 Agent | FROZEN | 只读，等待负责人 |
| `QuNaEr/Models/Categories.swift` | 待指定分类/API 整合 Agent | FROZEN | 只读，等待负责人 |
| `QuNaEr/ViewModels/PlaceSearchViewModel.swift` | 待指定公共接口整合 Agent | FROZEN | 只读，等待负责人 |
| `QuNaEr/Services/MapLinkParser.swift` | 待指定地图链接整合 Agent | FROZEN | 只读，等待负责人 |
| `QuNaEr/Views/Places/PlaceFormView.swift` | 待指定地点模块整合 Agent | FROZEN | 只读，等待负责人 |
| `QuNaErTests/**` | 待指定测试整合 Agent | FROZEN | 只读，等待负责人 |
| `README.md` | 待指定基线负责人 | FROZEN | 只读，等待负责人 |
| `AGENT_DIFF_REVIEW_PROTOCOL.md` | 多 Agent 协作监控者 | ACTIVE | 可追加更严格 diff 审查协议，不得降低影响分析要求 |
| `AGENT_SUBMISSION_PROTOCOL.md` | 多 Agent 协作监控者 | ACTIVE | 可追加更严格提交协议，不得降低登记和审查要求 |
| `AGENT_SYNC_NOTIFICATIONS.md` | 多 Agent 协作监控者 | ACTIVE | 可追加同步通知，不得删除未确认通知 |
| `ARCHITECTURE_GUARDRAILS.md` | 多 Agent 协作监控者 | ACTIVE | 可追加更严格架构边界，不得放宽当前原生 iOS / SwiftUI / SwiftData 架构要求 |
| `CURRENT_COORDINATION_DECISIONS.md` | 多 Agent 协作监控者 | ACTIVE | 可追加更具体当前裁决，不得放宽等待、只读或冻结要求 |
| `PUBLIC_INTERFACE_CONTRACTS.md` | 多 Agent 协作监控者 | ACTIVE | 可追加当前代码证据和更严格契约约束，不得删除既有契约 |
| 协作治理文件 | 多 Agent 协作监控者 | ACTIVE | 可追加更严格规则，不得降低准入 |

## 冲突监控规则

- 新 Agent 开工前必须确认本文件没有占用同一文件或模块。
- 如果目标文件在文件占用表中为 FROZEN，必须等待对应整合 Agent。
- 如果登记或审查不符合 `AGENT_SUBMISSION_PROTOCOL.md`，该 Agent 不得进入 ACTIVE。
- 如果 diff、patch 或完成审查不符合 `AGENT_DIFF_REVIEW_PROTOCOL.md`，该 Agent 不得解除占用或合并。
- 如果任务触碰 `ARCHITECTURE_GUARDRAILS.md` 中的技术栈、目录职责、层级边界或禁止偏离项但未完成架构边界审查，该 Agent 不得进入 ACTIVE。
- 如果需要其他 Agent 同步但没有 `AGENT_SYNC_NOTIFICATIONS.md` 记录，该 Agent 不得解除占用或合并。
- 如果两个 Agent 需要修改同一文件，后到 Agent 必须只读等待。
- 如果两个非 DONE Agent 的“占用文件 / 模块”包含同一文件、同一模块、父子路径或 glob 覆盖关系，必须指定一个 Agent 先改，另一个 Agent 只读等待；审计脚本会按精确占用项、`/**`、`/*` 和目录前缀阻断重复或重叠占用。
- 如果非 DONE Agent 占用的文件或模块被文件占用表中的 FROZEN 项精确命中、父子路径命中或 glob 覆盖，且当前所有者不是该 Agent，该 Agent 必须等待对应整合 Agent。
- 如果两个 Agent 需要修改同一公共接口，必须按 `CONFLICT_RESOLUTION_PLAYBOOK.md` 指定最终整合 Agent。
- 如果任务命中 `CURRENT_COORDINATION_DECISIONS.md` 中的决策，必须按对应 DEC 的先后顺序、等待者、只读范围和最终整合者执行。
- 如果任务会改变 `PUBLIC_INTERFACE_CONTRACTS.md` 中列出的字段、类型、服务签名、错误类型或隐式依赖，必须先指定公共接口整合 Agent。
- 如果任务需要修改 `project.pbxproj`，必须由工程整合 Agent 统一处理。
- 当前 `main` 无初始提交时，除“多 Agent 协作监控者”的治理任务外，不得出现 ACTIVE 业务 Agent；审计脚本会阻断此类条目。
- 本文件中的非监控 Agent 任务必须能在 `AGENT_CHANGE_REGISTRY.md` 找到对应 `START-*` 登记；ACTIVE 或 WAITING 状态必须对应 ACCEPTED 的 `START-*`。
- 已 ACCEPTED 的非监控 `START-*` 必须在本文件有任务行；任务行的“占用文件 / 模块”不得超出 `START-*` 的“需要占用的文件 / 模块”，也不得遗漏已登记占用项。

## 新任务登记格式

```text
| Agent 名称 | 当前任务 | 分支 | PLANNED / ACTIVE / WAITING / BLOCKED / DONE | 文件列表 | 冲突状态 | 下一步 |
```

新增任务时，必须同步更新：

- `AGENT_CHANGE_REGISTRY.md` 的开工登记。
- 本文件的当前活跃 Agent 表。
- 本文件的文件占用表。
- “占用文件 / 模块”必须使用具体文件、目录 glob 或模块名；多个占用项用逗号分隔。`目录/**` 会覆盖所有子文件，`目录/*` 会覆盖单层子文件，便于审计脚本发现重复、父子路径和 glob 重叠占用。
- 任务行的占用项必须与对应 `START-*` 的“需要占用的文件 / 模块”保持一致；如果开工后需要扩大范围，先补交范围变更登记，不得直接扩大任务看板占用。
- ACTIVE 或 WAITING 状态只能在对应 `START-*` 被 ACCEPTED 后设置。
- 如命中公共区域，还必须更新 `CONFLICT_RESOLUTION_PLAYBOOK.md` 或引用既有裁决规则。

## 解除占用条件

文件占用只有在以下条件全部满足后才能解除：

- Agent 已提交完成审查。
- 相关测试和审计检查已运行。
- 需要同步的 Agent 已被通知。
- 对应 `SYNC-*` 通知已记录。
- 整合 Agent 或基线负责人确认可以释放。
