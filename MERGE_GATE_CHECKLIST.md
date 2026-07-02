# 合并准入清单

更新时间：2026-07-03

本文件定义多 Agent 开发的合并 gate。任何 Agent 的变更在进入主分支前，必须满足对应 gate。若任一必需项未满足，合并建议必须为“暂缓合并”。

## Gate 0：初始基线

适用范围：当前 `main` 尚无初始提交时。

必须满足：

- `REG-001` 已在 `AGENT_CHANGE_REGISTRY.md` 完成。
- `BASELINE_CANDIDATE_MANIFEST.md` 中的所有待确认项已经被基线负责人确认。
- `ARCHITECTURE_GUARDRAILS.md` 已确认并作为架构偏离审查源。
- `AGENT_DIFF_REVIEW_PROTOCOL.md` 已确认并作为后续 Agent diff 审查协议。
- `AGENT_SUBMISSION_PROTOCOL.md` 已确认并作为后续 Agent 提交有效性协议。
- `AGENT_SYNC_NOTIFICATIONS.md` 已确认并作为后续 Agent 同步通知台账。
- `BRANCH_STRATEGY.md` 已确认并作为后续分支规则。
- `CONFLICT_RESOLUTION_PLAYBOOK.md` 已确认并作为冲突裁决规则。
- `CURRENT_COORDINATION_DECISIONS.md` 已确认并作为当前冲突热点的具体执行顺序。
- `PUBLIC_INTERFACE_CONTRACTS.md` 已确认并作为公共接口契约源。
- 当前所有进入初始提交的文件已被确认属于初始工程基线。
- 后续功能变更已经移出初始提交，或被明确登记为初始基线的一部分。
- `bash Scripts/audit_agent_registry.sh` 不再因为缺少初始提交以外的问题失败。
- 初始基线建立后，后续工作分支必须符合 `BRANCH_STRATEGY.md` 命名规则。

未满足时：

- 风险等级：BLOCKING。
- 合并建议：暂缓合并。
- 指令：基线负责人先完成 `REG-001`，其他 Agent 只读等待。

## Gate 1：开工登记

每个 Agent 开始修改前必须满足：

- 登记格式和有效性符合 `AGENT_SUBMISSION_PROTOCOL.md`。
- 已在 `AGENT_CHANGE_REGISTRY.md` 的“开工登记提交”区提交完整登记。
- 登记包含预计修改、新增、删除文件。
- 登记说明是否涉及 SwiftData / API / 类型 / 路由 / 状态管理 / 配置。
- 登记说明是否涉及 `PUBLIC_INTERFACE_CONTRACTS.md` 中的契约。
- 登记说明是否涉及 `ARCHITECTURE_GUARDRAILS.md` 中的架构边界。
- 登记说明是否涉及冻结区，以及对应整合 Agent。
- 登记说明会暴露或修改的接口。
- 登记说明是否需要其他 Agent 配合。
- 登记说明需要占用的文件 / 模块和计划运行的测试。
- 计划运行的测试必须是具体命令或验证项，不允许写“无”“待定”或“看情况”。
- 需要占用的文件 / 模块不得与其他非 DONE Agent 的占用项形成精确路径、父子路径、`/**` 或 `/*` glob 重叠。
- 登记被 ACCEPTED 后必须同步到 `ACTIVE_AGENT_TASKS.md`，且任务看板占用项不得超出该 `START-*` 的“需要占用的文件 / 模块”。

未满足时：

- 风险等级：BLOCKING。
- 合并建议：暂缓合并。
- 指令：该 Agent 不允许开始修改。

## Gate 2：冻结区处理

命中以下任一文件或目录时，必须先指定整合 Agent：

- `QuNaEr.xcodeproj/project.pbxproj`
- `QuNaEr/Models/**`
- `QuNaEr/ViewModels/**`
- `QuNaEr/Services/**`
- `QuNaEr/Views/Places/PlaceFormView.swift`
- `QuNaEr/Views/Components/**`
- `QuNaEr/Utilities/AppModelContainerFactory.swift`
- `QuNaEr/Resources/Assets.xcassets/**`
- `QuNaErTests/**`
- `ARCHITECTURE_GUARDRAILS.md`
- `AGENT_DIFF_REVIEW_PROTOCOL.md`
- `AGENT_SUBMISSION_PROTOCOL.md`
- `AGENT_SYNC_NOTIFICATIONS.md`
- `CURRENT_COORDINATION_DECISIONS.md`
- `PUBLIC_INTERFACE_CONTRACTS.md`
- 协作治理文件和审计脚本

未满足时：

- 风险等级：HIGH 或 BLOCKING。
- 合并建议：需要指定一个 Agent 统一整合。
- 指令：其他 Agent 对冻结区只读等待；子文件命中父级 FROZEN glob 时同样必须等待对应整合 Agent。

## Gate 3：公共接口与 schema

修改以下内容时，必须完成影响说明：

- `ARCHITECTURE_GUARDRAILS.md` 中列出的技术栈、层级边界或禁止偏离项。
- `PUBLIC_INTERFACE_CONTRACTS.md` 中列出的字段、类型、服务签名和隐式依赖。
- `CURRENT_COORDINATION_DECISIONS.md` 中当前冲突热点的先后顺序、等待者、只读范围或最终整合者。
- SwiftData `@Model` 字段、关系、默认值、唯一约束。
- enum raw value、分类顺序、展示属性。
- `PlaceSearchSelection` 字段和初始化器。
- `MapLinkParser.importPlace(from:)` 返回值、错误类型、异步行为。
- `AppModelContainerFactory.schema`。
- 共享组件 props、公共工具函数、服务函数签名。

未满足时：

- 风险等级：HIGH。
- 如删除或重命名持久化字段，风险等级：BLOCKING。
- 合并建议：需要先解决冲突并补充测试。

## Gate 4：完成审查

每个 Agent 完成后必须在 `AGENT_CHANGE_REGISTRY.md` 的“完成审查提交”区提交：

- 符合 `AGENT_SUBMISSION_PROTOCOL.md` 的完成审查条目。
- 符合 `AGENT_DIFF_REVIEW_PROTOCOL.md` 的 diff 影响分析。
- 实际修改文件列表。
- 新增文件列表。
- 删除文件列表。
- 实际修改、新增、删除文件必须被对应 ACCEPTED `START-*` 的预计修改、新增、删除文件或占用范围覆盖；超出范围时必须先补交范围变更登记。
- 关键 diff 摘要。
- 修改的公共接口。
- 修改的类型定义。
- 修改的 API 契约。
- 修改的数据库结构。
- 是否保持当前架构边界。
- 修改的依赖项。
- 修改的公共契约章节。
- 已运行的测试。
- 未覆盖的风险。
- 是否需要其他 Agent 重新同步。
- 文件占用解除建议。
- 已运行的测试必须包含命令和结果；没有运行时必须写明不可运行原因、补测责任人和风险等级。
- 如果修改公共接口、类型定义、API 契约、数据库结构、依赖项或公共契约章节，必须存在 `触发登记 / 审查` 指向该 `REVIEW-*` 的 `SYNC-*` 记录。

未满足时：

- 风险等级：BLOCKING。
- 合并建议：暂缓合并。

## Gate 5：验证命令

最低检查：

```sh
bash Scripts/audit_agent_registry.sh
xcodebuild -list -project QuNaEr.xcodeproj
git diff --check
plutil -lint QuNaEr.xcodeproj/project.pbxproj
jq empty QuNaEr/Resources/Assets.xcassets/Contents.json QuNaEr/Resources/Assets.xcassets/AccentColor.colorset/Contents.json
```

有可用 simulator 时：

```sh
xcodebuild -project QuNaEr.xcodeproj -scheme QuNaEr -destination 'platform=iOS Simulator,name=iPhone 17' test
```

未满足时：

- 风险等级：HIGH。
- 如果 build/test 失败，风险等级：BLOCKING。
- 合并建议：需要补充测试或先解决冲突。

## Gate 6：同步要求

以下情况必须通知其他 Agent 重新同步：

- 修改 SwiftData schema。
- 修改 `project.pbxproj` target membership。
- 修改 `PlaceSearchSelection`、`MapLinkParser`、`TripPlaceCategory`。
- 修改共享组件或全局主题。
- 修改测试 target 或公共测试基建。
- 重构目录或移动文件。
- 修改 `AGENT_DIFF_REVIEW_PROTOCOL.md`、`AGENT_SUBMISSION_PROTOCOL.md`、`PUBLIC_INTERFACE_CONTRACTS.md` 或合并 Gate。
- 修改 `ARCHITECTURE_GUARDRAILS.md` 或引入架构偏离。
- 修改 `CURRENT_COORDINATION_DECISIONS.md` 的当前协调裁决。
- 任何违反 `BRANCH_STRATEGY.md` 的分支来源、分支命名或合并目标。
- 初始基线建立后直接在 `main` 上产生未提交变更。

必须满足：

- 已在 `AGENT_SYNC_NOTIFICATIONS.md` 追加对应 `SYNC-*` 记录。
- `SYNC-*` 的 `触发登记 / 审查` 必须能回指触发同步要求的 `START-*`、`REVIEW-*`、`REG-*` 或 `DEC-*`。
- 通知记录列出具体 Agent、模块、同步信息和需要执行的动作。
- 涉及 schema、公共接口、target membership 或治理规则时，通知状态必须为 ACKED，或合并建议保持“暂缓合并”。
- ACKED 通知必须包含具体 `ACK 确认 Agent`、`ACK 确认时间`、`ACK 确认动作` 和 `ACK 证据`；缺少任一项时按未确认处理。

未满足时：

- 风险等级：HIGH。
- 合并建议：需要先同步 main。

## 合并判定

- 可以合并：所有 gate 通过，且审计脚本无 BLOCKING。
- 暂缓合并：登记、完成审查、验证命令或测试覆盖不完整。
- 需要先同步 main：目标分支落后基线、依赖旧接口或分支来源/命名不符合 `BRANCH_STRATEGY.md`。
- 需要先解决冲突：同文件、同 schema、同 API 或相邻代码块存在冲突。
- 需要指定一个 Agent 统一整合：命中冻结区或多个 Agent 修改公共区域。
- 冲突裁决：按 `CONFLICT_RESOLUTION_PLAYBOOK.md` 判断谁先改、谁等待、谁只读、谁整合。
- 需要补充测试：公共接口、schema、服务契约或关键 UI 流程缺少覆盖。
