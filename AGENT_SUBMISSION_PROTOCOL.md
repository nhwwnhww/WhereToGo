# Agent 提交流程协议

更新时间：2026-07-03

本文件定义 Agent 开工登记、完成审查和监控评估的有效性标准。所有提交必须写入 `AGENT_CHANGE_REGISTRY.md`，并同步更新 `ACTIVE_AGENT_TASKS.md`。完成审查、diff、patch 和 PR 摘要还必须按 `AGENT_DIFF_REVIEW_PROTOCOL.md` 做影响分析。缺少本协议要求的信息时，提交状态为 REJECTED，相关 Agent 不允许开始修改或合并变更。

## 适用范围

本协议适用于以下动作：

- 新 Agent 准备开始修改代码、测试、资源、配置或治理文件。
- 已登记 Agent 扩大修改范围、触碰冻结区或新增公共接口影响。
- Agent 完成任务后请求合并、审查或解除文件占用。
- Agent 提交 diff、patch、PR 摘要或变更说明。
- 多个 Agent 的任务出现文件、模块、接口、schema、服务签名或测试 target 重叠。

## 开工登记有效性

开工登记必须写入 `AGENT_CHANGE_REGISTRY.md` 的“开工登记提交”区，并包含以下字段：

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

有效登记必须满足：

- `状态` 初始只能为 PENDING，监控者评估后才能改为 ACCEPTED、REJECTED 或 BLOCKED。
- 所有文件路径必须具体到文件或明确目录 glob，不允许只写“相关文件”“若干页面”“待定”。
- `预计修改文件`、`预计新增文件`、`预计删除文件` 必须分别列出；没有则写“无”。
- `会暴露或修改的接口` 必须说明具体类型、函数、字段、组件 props、schema 字段、环境变量、资源名或配置项；没有则写“无公共接口修改”。
- 命中冻结区时必须写明整合 Agent；未指定整合 Agent 时状态为 BLOCKED。
- 涉及公共契约时必须引用 `PUBLIC_INTERFACE_CONTRACTS.md` 的具体章节或契约名。
- 涉及架构边界时必须引用 `ARCHITECTURE_GUARDRAILS.md` 的具体章节，并说明是否偏离当前 SwiftUI + SwiftData 原生 iOS 架构。
- 需要其他 Agent 配合时必须说明谁等待、谁只读、谁负责最终整合。
- `计划运行的测试` 必须列出具体命令或验证项；不能写“无”“待定”或“看情况”。

## 完成审查有效性

完成审查必须写入 `AGENT_CHANGE_REGISTRY.md` 的“完成审查提交”区，并包含以下字段：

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

有效完成审查必须满足：

- `对应开工登记` 必须指向一个已 ACCEPTED 的 `START-*` 条目。
- 实际修改范围不得超出开工登记；`实际修改文件列表`、`新增文件列表`、`删除文件列表` 必须分别被对应 `START-*` 的 `预计修改文件`、`预计新增文件`、`预计删除文件` 或 `需要占用的文件 / 模块` 覆盖。超出时必须先补交范围变更登记。
- 修改公共接口、schema、服务签名、测试 target、共享组件或资源时，必须列出受影响文件和同步对象。
- 修改架构边界、技术栈、目录职责、层级边界或引入新持久化/后端/远程服务时，必须列出用户批准的架构决策和受影响 Agent；没有批准时状态为 BLOCKED。
- `已运行的测试` 必须包含命令和结果；没有运行时必须写明不可运行原因、补测责任人和风险等级，并把风险等级提高到 HIGH 或 BLOCKING。
- diff 影响分析必须符合 `AGENT_DIFF_REVIEW_PROTOCOL.md`。
- `未覆盖的风险` 不得写“无”，除非测试和审计证据能覆盖本协议要求的全部影响面。
- 需要其他 Agent 重新同步时，必须列出 Agent 名称、接口变化和同步动作。
- 需要其他 Agent 重新同步时，必须在 `AGENT_SYNC_NOTIFICATIONS.md` 追加对应 `SYNC-*` 记录。
- `修改的公共接口`、`修改的类型定义`、`修改的 API 契约`、`修改的数据库结构`、`修改的依赖项` 或 `修改的公共契约章节` 任一项不为“无”时，必须在 `AGENT_SYNC_NOTIFICATIONS.md` 追加 `触发登记 / 审查` 指向该 `REVIEW-*` 的通知记录。

## 脚本校验范围

`bash Scripts/audit_agent_registry.sh` 会对 `AGENT_CHANGE_REGISTRY.md` 中的 `START-*` 和 `REVIEW-*` 条目执行结构校验。

当前脚本会检查：

- `START-*` 条目是否包含开工登记全部必填字段。
- `REVIEW-*` 条目是否包含完成审查全部必填字段。
- 架构边界字段是否存在，作为判定 `ARCHITECTURE_GUARDRAILS.md` 影响面的最低证据。
- `ACTIVE_AGENT_TASKS.md` 中的非监控 Agent 是否存在对应 `START-*` 登记，且 ACTIVE / WAITING 是否对应 ACCEPTED 的 `START-*`。
- `ACTIVE_AGENT_TASKS.md` 中是否存在多个非 DONE Agent 重复占用同一文件 / 模块、父子路径或 glob 覆盖关系，或非 owner Agent 占用被 FROZEN 区域覆盖的文件 / 模块。
- 已 ACCEPTED 的非监控 `START-*` 是否存在任务看板行，且任务看板占用项是否被该 `START-*` 的“需要占用的文件 / 模块”覆盖。
- `状态` 是否为 `PENDING`、`ACCEPTED`、`REJECTED` 或 `BLOCKED`。
- `REVIEW-*` 的 `对应开工登记` 是否存在。
- `REVIEW-*` 指向的开工登记是否为 `ACCEPTED`。
- `REVIEW-*` 的实际修改、新增、删除文件是否超出对应 ACCEPTED `START-*` 的预计范围和占用范围。
- 是否出现 `ARCHITECTURE_GUARDRAILS.md` 禁止的 Web / Node / Prisma / 后端路径。
- `计划运行的测试` 是否为具体命令或验证项。
- `已运行的测试` 是否包含命令和结果，或明确不可运行原因。
- `REVIEW-*` 声明需要其他 Agent 重新同步或修改公共接口 / 类型 / API / 数据库 / 依赖 / 公共契约时，是否存在引用该 `REVIEW-*` 的 `SYNC-*` 通知。
- 字段值是否使用“待定”“相关文件”“若干页面”“看情况”“无影响”等无证据占位表达。

脚本校验只能证明条目结构满足最低要求，不能替代监控者按 `AGENT_DIFF_REVIEW_PROTOCOL.md` 做代码关联度、公共契约、冲突和测试覆盖审查。

## 范围锁定

开工登记被 ACCEPTED 后，Agent 只能修改登记范围内的文件和契约。

开工登记被 ACCEPTED 前，`ACTIVE_AGENT_TASKS.md` 不能把该 Agent 标为 ACTIVE 或 WAITING；只能记录为 PLANNED 或 BLOCKED，并说明等待的登记项。

开工登记被 ACCEPTED 后，`ACTIVE_AGENT_TASKS.md` 必须存在对应任务行，并且任务行的“占用文件 / 模块”必须与 `START-*` 的“需要占用的文件 / 模块”一致或被其覆盖。任务看板不得直接扩大占用范围；需要扩大时先补交范围变更登记。

以下情况必须暂停修改并补交登记：

- 需要修改未登记文件。
- 需要新增 Swift 文件并接入 `project.pbxproj`。
- 需要修改 `PUBLIC_INTERFACE_CONTRACTS.md` 已列出的契约。
- 需要修改 `ARCHITECTURE_GUARDRAILS.md` 已列出的技术栈、目录职责、层级边界或禁止偏离项。
- 需要修改 SwiftData `@Model` 字段、关系、默认值或 enum raw value。
- 需要修改共享组件、App 入口、全局主题、资源、测试 target 或构建配置。
- 发现另一个 Agent 已占用相同文件、模块、契约、父级目录 glob 或子路径。
- 完成审查准备列出的实际修改、新增或删除文件超出了已 ACCEPTED 的 `START-*` 预计范围。

## 缺失信息处理

监控者必须按以下规则处理不完整提交：

- 缺少必填字段：REJECTED。
- 字段只有“待定”“相关文件”“看情况”“无影响”但没有证据：REJECTED。
- 命中冻结区但没有整合 Agent：BLOCKED。
- 修改公共契约但没有列出同步对象：BLOCKED。
- 触碰架构边界但没有说明是否保持当前架构：BLOCKED。
- 引入 `ARCHITECTURE_GUARDRAILS.md` 禁止的技术方向且没有用户批准：BLOCKING。
- 修改 schema 或 enum raw value 但没有迁移/兼容说明：BLOCKED。
- 完成审查没有测试结果或审计结果：REJECTED，除非说明不可运行原因并给出补测责任人。

## 风险评估输出

监控者评估任何开工登记、完成审查或 diff 时，必须输出：

```text
## 多 Agent 协作监控报告

### 1. 当前变更摘要
### 2. 涉及文件
### 3. 代码关联度分析
### 4. 与其他 Agent 的潜在冲突
### 5. 风险等级
### 6. 必须同步的信息
### 7. 合并建议
### 8. 下一步行动
```

风险等级必须按以下最低线判定：

- 只改独立局部 UI，且不改公共接口：LOW。
- 影响模块内部多个文件或依赖公共工具、类型、组件：MEDIUM。
- 修改公共类型、SwiftData 模型、服务契约、共享组件、App 入口、全局样式、构建配置、测试 target、资源或依赖版本：HIGH。
- 已与其他 Agent 文件、schema、接口、target membership 或目录重构冲突，或会导致其他 Agent 当前工作失效：BLOCKING。

## 同步与占用更新

开工登记 ACCEPTED 后必须同步：

- `ACTIVE_AGENT_TASKS.md` 当前活跃 Agent 表。
- `ACTIVE_AGENT_TASKS.md` 文件占用表。
- `ACTIVE_AGENT_TASKS.md` 中的占用项必须与该 `START-*` 的“需要占用的文件 / 模块”一致或被其覆盖。
- 如果需要其他 Agent 配合，必须在 `AGENT_SYNC_NOTIFICATIONS.md` 追加通知记录。
- 必要时同步 `CONFLICT_RESOLUTION_PLAYBOOK.md` 的冲突裁决。
- 必要时同步 `PUBLIC_INTERFACE_CONTRACTS.md` 的契约变化。

完成审查 ACCEPTED 后才能解除占用，解除前必须满足：

- 完成审查已列出实际修改范围。
- 审计脚本和必要测试已运行。
- 受影响 Agent 已被明确通知。
- `AGENT_SYNC_NOTIFICATIONS.md` 中对应通知已记录。
- 需要 ACK 的同步通知必须包含具体 `ACK 确认 Agent`、`ACK 确认时间`、`ACK 确认动作` 和 `ACK 证据`。
- 整合 Agent 或基线负责人确认可以释放。

## 当前阶段强制结论

当前 `main` 尚无初始提交，因此：

- 所有功能开工登记默认 BLOCKED，直到 `REG-001` 完成。
- 只允许基线确认、登记补齐、完成审查补齐、协作治理、构建测试验证和初始提交准备。
- 任何要求修改业务源码的 Agent 必须只读等待。
