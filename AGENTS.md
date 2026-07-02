# 多 Agent 协作监控规则

项目名称：玩啥儿

当前代码库识别结果：原生 iOS 项目，使用 SwiftUI、SwiftData、Xcode project。应用源码位于 `QuNaEr/`，测试位于 `QuNaErTests/`，工程文件为 `QuNaEr.xcodeproj/project.pbxproj`。

## 当前准入状态

- 当前 `main` 尚未建立初始提交时，禁止任何 Agent 直接开始功能开发。
- 建议先创建一次“初始工程基线”提交，再从该基线创建独立任务分支。
- 每个 Agent 必须使用独立分支，禁止直接在 `main` 上开发功能。
- 合并前必须至少通过 `xcodebuild -list -project QuNaEr.xcodeproj`、`git diff --check`，并在有可用 simulator 时运行 `QuNaEr` scheme 的测试。

## 重点保护区域

以下文件或目录默认属于公共高风险区域：

- `.gitignore`
- `QuNaEr.xcodeproj/project.pbxproj`
- `QuNaEr/App/**`
- `QuNaEr/Models/**`
- `QuNaEr/Services/**`
- `QuNaEr/ViewModels/**`
- `QuNaEr/Utilities/**`
- `QuNaEr/Views/**`
- `QuNaEr/Resources/**`
- `QuNaErTests/**`
- `ARCHITECTURE_GUARDRAILS.md`
- `ACTIVE_AGENT_TASKS.md`
- `AGENT_DIFF_REVIEW_PROTOCOL.md`
- `AGENT_SUBMISSION_PROTOCOL.md`
- `AGENT_SYNC_NOTIFICATIONS.md`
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

修改这些区域时，风险等级至少为 HIGH，除非能证明变更只影响独立测试或纯文档。

## 开工登记要求

每个 Agent 开始工作前必须提交：

```text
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

登记信息必须按 `AGENT_SUBMISSION_PROTOCOL.md` 提交到 `AGENT_CHANGE_REGISTRY.md` 的“开工登记提交”区。信息不完整时，不允许开始修改。特别是涉及 SwiftData `@Model`、共享组件、服务层、Xcode 工程文件、测试 target 的任务，必须先登记。

## 完成审查要求

每个 Agent 完成任务后必须提交：

```text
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

完成审查信息必须按 `AGENT_SUBMISSION_PROTOCOL.md` 提交到 `AGENT_CHANGE_REGISTRY.md` 的“完成审查提交”区，并按 `AGENT_DIFF_REVIEW_PROTOCOL.md` 接受 diff 审查。没有完成审查信息时，不允许合并。

## 风险等级

- LOW：只影响独立文件或局部 UI，不改公共接口。
- MEDIUM：影响模块内部多个文件，或依赖公共工具、类型、组件。
- HIGH：修改公共类型、SwiftData 模型、服务契约、导航入口、全局样式、构建配置、测试 target、资源、依赖版本或 Xcode 工程文件。
- BLOCKING：已经与其他 Agent 的变更冲突，或会导致其他 Agent 当前工作失效。

## 冻结与整合规则

- 多个 Agent 需要修改 `QuNaEr.xcodeproj/project.pbxproj` 时，冻结该文件，由一个整合 Agent 统一添加文件引用。
- 多个 Agent 需要修改 `QuNaEr/Models/**` 或 `AppModelContainerFactory.swift` 时，冻结 SwiftData schema，由一个整合 Agent 统一设计和迁移。
- 多个 Agent 需要修改 `PUBLIC_INTERFACE_CONTRACTS.md` 中列出的字段、类型、服务签名或隐式契约时，冻结公共接口，由一个整合 Agent 统一裁决。
- 任何偏离当前 SwiftUI + SwiftData 原生 iOS 架构的任务，必须先按 `ARCHITECTURE_GUARDRAILS.md` 登记并接受审查。
- 当前已知冲突热点必须按 `CURRENT_COORDINATION_DECISIONS.md` 判断谁先改、谁等待、谁只读和谁最终整合。
- 需要其他 Agent 重新同步时，必须在 `AGENT_SYNC_NOTIFICATIONS.md` 追加通知记录。
- 多个 Agent 需要修改 `AppRootView.swift` 或 Tab / Navigation 入口时，冻结入口文件，由一个整合 Agent 统一接线。
- 多个 Agent 需要修改 `AppTheme.swift` 或 `Views/Components/**` 时，先确认组件 API，再允许业务页面接入。
- 多个 Agent 同时修改同一 feature 目录时，按任务拆分文件所有权；无法拆分时指定一个 Agent 先改，其他 Agent 等待同步。

## SwiftData 约束

- 修改 `@Model` 字段、关系、唯一约束、默认值或 enum raw value 时，默认 HIGH。
- 删除或重命名持久化字段时，默认 BLOCKING，除非同时提供迁移方案和回归测试。
- 新增 model 时必须同步 `AppModelContainerFactory.schema`、预览数据和测试。
- 修改 `Trip`、`TripPlace`、`Expense`、`PhotoEntry`、`NoteEntry` 会影响列表、详情、表单、Dashboard、Timeline、Map、Export 和测试。
- 修改 `PUBLIC_INTERFACE_CONTRACTS.md` 中任一公共契约时，必须在完成审查中列出受影响模块、同步对象和测试缺口。
- Agent 提交 diff、patch、PR 摘要或变更说明时，监控者必须按 `AGENT_DIFF_REVIEW_PROTOCOL.md` 判断影响面、冲突和测试覆盖。

## Xcode 工程约束

- 新增 Swift 文件通常需要修改 `QuNaEr.xcodeproj/project.pbxproj`。
- `project.pbxproj` 是高冲突文件，不允许多个 Agent 手工并行编辑。
- 新增测试文件必须确认已加入 `QuNaErTests` target。
- 新增资源必须确认已加入 app target 的资源构建阶段。

## 必跑检查

根据变更范围选择检查：

```sh
bash Scripts/audit_agent_registry.sh
xcodebuild -list -project QuNaEr.xcodeproj
git diff --check
plutil -lint QuNaEr.xcodeproj/project.pbxproj
jq empty QuNaEr/Resources/Assets.xcassets/Contents.json QuNaEr/Resources/Assets.xcassets/AccentColor.colorset/Contents.json
```

有可用 simulator 时运行：

```sh
xcodebuild -project QuNaEr.xcodeproj -scheme QuNaEr -destination 'platform=iOS Simulator,name=iPhone 17' test
```

如 simulator 名称不同，先用 `xcrun simctl list devices available` 确认可用设备。

## 监控报告格式

每次评估必须使用：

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
