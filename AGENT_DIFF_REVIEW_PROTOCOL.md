# Agent Diff 审查协议

更新时间：2026-07-03

本文件定义 Agent 提交变更说明、diff 或完成审查后，监控者必须执行的影响分析和冲突预警流程。任何合并建议都必须基于本协议、`ARCHITECTURE_GUARDRAILS.md`、`AGENT_SUBMISSION_PROTOCOL.md`、`PUBLIC_INTERFACE_CONTRACTS.md`、`MODULE_DEPENDENCY_MAP.md` 和 `MERGE_GATE_CHECKLIST.md`。

## 适用范围

本协议适用于以下输入：

- Agent 提交的变更说明。
- Agent 提交的 patch、diff、文件列表或 PR 摘要。
- `AGENT_CHANGE_REGISTRY.md` 中的完成审查条目。
- 监控者从 `git diff`、`git status`、`git show`、测试输出或审计脚本中发现的变更。

## 变更说明输入要求

Agent 提交 diff 或变更说明时，必须同时提供：

- 对应开工登记编号。
- 实际修改文件列表。
- 新增文件列表。
- 删除文件列表。
- 关键 diff 摘要。
- 修改的公共接口。
- 修改的类型定义。
- 修改的 API 契约。
- 修改的数据库结构或 SwiftData schema。
- 是否涉及架构边界或技术栈变化。
- 修改的依赖项、资源、target membership 或构建配置。
- 已运行的测试命令和结果。
- 未覆盖风险。
- 需要其他 Agent 重新同步的接口、文件和原因。

缺少以上任一信息时，审查结论为 REJECTED 或 BLOCKING，不允许合并。

## Diff 范围提取

监控者收到 diff 后必须先提取：

- 新增、修改、删除文件。
- 同文件相邻代码块是否被多个 Agent 修改。
- 是否命中冻结区或受保护文件。
- 是否超出对应开工登记范围；`实际修改文件列表`、`新增文件列表`、`删除文件列表` 必须分别被对应 `START-*` 的预计修改、新增、删除文件或占用范围覆盖。
- 是否新增 Swift 文件、资源或测试但未同步 `QuNaEr.xcodeproj/project.pbxproj`。
- 是否移动、重命名或删除路径，导致其他 Agent 仍在旧路径开发。

最低命令参考：

```sh
git status --short --branch --untracked-files=all
git diff --name-status
git diff --stat
git diff --check
bash Scripts/audit_agent_registry.sh
```

在 `main` 尚无初始提交时，`git diff` 对未跟踪文件覆盖不足，必须同时参考 `git status --untracked-files=all` 和 `BASELINE_CANDIDATE_MANIFEST.md`。

## 代码关联度分析

监控者必须按文件路径和契约同时判断影响面：

- `QuNaEr/Models/**`：SwiftData schema、enum raw value、持久化兼容、预览数据、测试。
- `QuNaEr/Utilities/AppModelContainerFactory.swift`：schema 注册、容器构建、预览和测试容器。
- `QuNaEr/ViewModels/**`：公共选择类型、异步状态、MapKit 依赖、UI 调用方。
- `QuNaEr/Services/**`：服务函数签名、错误类型、本地文件、导出格式、网络/MapKit 行为。
- `QuNaEr/Views/Components/**`：共享组件 props、binding、样式和所有调用方。
- `QuNaEr/App/**`：App 入口、Tab / Navigation、SwiftData 注入。
- `QuNaEr.xcodeproj/project.pbxproj`：target membership、资源接入、测试 target。
- `QuNaErTests/**`：测试 target、覆盖边界、公共契约回归。
- `ARCHITECTURE_GUARDRAILS.md`：技术栈、目录职责、层级边界和禁止偏离项。
- 协作治理文件：登记、冻结、Gate、契约、审计脚本和冲突裁决。

如果路径和契约判断冲突，以更高风险等级为准。例如只改一个文件但修改 `PlaceSearchSelection` 字段，仍按公共接口 HIGH 或 BLOCKING 处理。

## 公共契约检查

任何 diff 涉及以下内容时，必须逐项对照 `PUBLIC_INTERFACE_CONTRACTS.md`：

- SwiftData `@Model` 字段、关系、默认值、唯一约束。
- `AppModelContainerFactory.schema` model 列表。
- enum raw value、`displayName`、`iconName`、`sortOrder`。
- `PlaceSearchSelection` 字段、初始化器、坐标格式和来源字段。
- `MapLinkParser.importPlace(from:)` 返回类型、错误类型、provider 文案、短链接行为。
- `ExportService` CSV 列顺序、文件名格式、日期格式、金额格式。
- `MoneyUtilities` 舍入、货币小数位、输入解析和格式化。
- `ImageStorageService` 文件名、安全路径、保存目录、压缩格式。
- `PhotoEntryService` 保存顺序、回滚策略和错误映射。
- 共享组件初始化参数、binding 类型、资源名和全局主题语义。

删除、重命名或改变持久化字段语义时，风险等级为 BLOCKING，除非同时提供迁移说明、兼容策略和回归测试。

## 架构偏离检查

任何 diff 涉及以下内容时，必须逐项对照 `ARCHITECTURE_GUARDRAILS.md`：

- 引入新技术栈、Web/PWA、后端、远程服务、账号系统或新持久化方式。
- 修改 App 入口、Tab / Navigation、ModelContainer 注入或 Preview 容器。
- 修改 SwiftData schema、公共服务、ViewModel 状态契约或共享组件 API。
- 把网络、文件系统、MapKit、图片、导出或持久化副作用放入不合适层级。
- 修改目录职责、模块边界或协作治理规则。

命中禁止偏离项时，风险等级为 BLOCKING，除非用户明确批准新的架构决策并补齐登记、公共契约、同步通知和测试计划。

## 合并冲突预警

以下任一情况必须预警：

- 多个 Agent 修改同一文件或相邻代码块。
- 一个 Agent 修改公共类型，另一个 Agent 仍依赖旧字段或旧初始化器。
- 一个 Agent 修改服务返回结构，另一个 Agent 修改调用方。
- 一个 Agent 修改 SwiftData schema，另一个 Agent 修改业务表单、列表、导出或测试。
- 一个 Agent 修改 `project.pbxproj`，另一个 Agent 新增源码、测试或资源。
- 一个 Agent 重构目录结构，另一个 Agent 仍在旧路径开发。
- 一个 Agent 修改全局主题、共享组件、App 入口、状态管理或构建配置。
- 一个 Agent 修改协作治理规则，另一个 Agent 的登记或审查依赖旧规则。

预警必须明确：

- 冲突文件或契约。
- 涉及 Agent。
- 当前所有者。
- 谁先改。
- 谁等待。
- 谁只读。
- 谁负责最终整合。

无法确认涉及 Agent 时，必须标记“缺失信息”，并把合并建议设为“暂缓合并”。

## 测试覆盖判断

监控者不能只接受“测试通过”作为充分证据，必须判断测试覆盖是否匹配变更范围：

- 修改 SwiftData schema：需要模型初始化、保存、读取、迁移/兼容说明和相关 UI 保存路径测试。
- 修改公共 enum：需要 raw value fallback、排序、展示调用方测试。
- 修改地点搜索或地图链接：需要解析器、错误路径、表单保存优先级和 MapKit/网络风险说明。
- 修改金额或导出：需要金额换算、CSV escaping、列顺序、文件名和格式测试。
- 修改图片服务：需要保存失败、模型保存失败、清理失败和安全路径测试。
- 修改共享组件：需要调用方编译和至少一个关键使用场景验证。
- 修改 `project.pbxproj`：需要 `xcodebuild -list`、build/test、target membership 验证。

测试缺口未解释时，风险等级至少为 HIGH。

## 同步通知

以下情况必须通知其他 Agent 重新同步：

- schema、公共类型、服务签名、错误类型或 enum raw value 变化。
- target membership、资源、构建配置或 App 入口变化。
- 共享组件 props、全局主题或公共工具函数变化。
- 文件移动、重命名或删除。
- 协作治理规则、提交协议、公共契约或合并 Gate 变化。

同步通知必须包含：

- 变化的文件。
- 变化的契约或接口。
- 受影响 Agent 或模块。
- 需要重新拉取、重写、补测或等待的动作。
- `AGENT_SYNC_NOTIFICATIONS.md` 中对应的 `SYNC-*` 记录。

完成审查中的 `修改的公共接口`、`修改的类型定义`、`修改的 API 契约`、`修改的数据库结构`、`修改的依赖项` 或 `修改的公共契约章节` 任一项不为“无”时，对应 `SYNC-*` 记录的 `触发登记 / 审查` 必须引用该 `REVIEW-*` 编号；否则视为未完成同步通知。

## 审查输出

每次 diff 审查必须使用：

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

如果上下文不足，必须在报告中列出缺失信息，并说明没有这些信息无法判断哪些风险。

## 当前阶段强制结论

当前 `main` 尚无初始提交，因此：

- 任何功能 diff 都不能合并到 `main`。
- 任何业务源码变更必须先归入 `REG-001` 初始基线确认，或移出到初始基线后的独立分支。
- 后续 Agent 提交 diff 时，必须先有符合 `AGENT_SUBMISSION_PROTOCOL.md` 的 ACCEPTED 开工登记。
