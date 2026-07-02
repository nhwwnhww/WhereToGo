# 冲突处理手册

更新时间：2026-07-02

本文件定义多 Agent 修改同一代码库时的冲突识别、裁决和执行顺序。任何 Agent 发现任务重叠、文件重叠、接口重叠或隐式依赖时，必须按本手册处理。当前已知冲突热点的具体执行顺序以 `CURRENT_COORDINATION_DECISIONS.md` 为准。

## 冲突等级

| 等级 | 判定 | 处理方式 |
| --- | --- | --- |
| 合理协作 | 任务目标一致，文件边界清楚，接口契约已冻结，只有一个 Agent 修改公共区域 | 允许并行，但必须登记依赖和同步点 |
| 潜在冲突 | 修改同一模块、同一 feature 目录、相邻 UI、同一服务调用或同一测试区域 | 暂停公共区域修改，指定文件所有权 |
| 高风险冲突 | 修改公共类型、SwiftData schema、服务契约、共享组件、Xcode 工程、测试 target | 冻结区域，指定整合 Agent |
| BLOCKING 冲突 | 已经修改同一文件、同一 API、同一 schema 字段，或一个 Agent 破坏另一个 Agent 的依赖 | 立即停止合并，统一整合后重新测试 |

## 必须冻结的冲突区域

以下区域一旦有两个以上 Agent 涉及，立即冻结：

- `QuNaEr.xcodeproj/project.pbxproj`
- `QuNaEr/Models/**`
- `QuNaEr/Utilities/AppModelContainerFactory.swift`
- `QuNaEr/ViewModels/PlaceSearchViewModel.swift`
- `QuNaEr/Services/MapLinkParser.swift`
- `QuNaEr/Views/Places/PlaceFormView.swift`
- `QuNaEr/Views/Components/**`
- `QuNaEr/Resources/Assets.xcassets/**`
- `QuNaErTests/**`
- `AGENT_DIFF_REVIEW_PROTOCOL.md`
- `AGENT_SUBMISSION_PROTOCOL.md`
- `CURRENT_COORDINATION_DECISIONS.md`
- `PUBLIC_INTERFACE_CONTRACTS.md`
- 协作治理文件和审计脚本

## 冲突裁决顺序

1. 基线负责人优先处理初始基线归属。
2. Schema 整合 Agent 优先处理 SwiftData 模型和 `AppModelContainerFactory.schema`。
3. 工程整合 Agent 优先处理 `project.pbxproj`、target membership 和资源接入。
4. 公共接口整合 Agent 优先处理 `PUBLIC_INTERFACE_CONTRACTS.md`、`PlaceSearchSelection`、`MapLinkParser`、`TripPlaceCategory`。
5. 业务 UI Agent 等待公共接口稳定后再接入。
6. 测试整合 Agent 最后补齐覆盖并确认 target。
7. 任何登记或审查有效性争议，按 `AGENT_SUBMISSION_PROTOCOL.md` 先判定，再进入文件冲突裁决。
8. 任何 diff、patch 或 PR 摘要的影响面争议，按 `AGENT_DIFF_REVIEW_PROTOCOL.md` 先判定，再进入合并建议。
9. 当前已知冲突热点按 `CURRENT_COORDINATION_DECISIONS.md` 的 DEC 顺序执行。

## 谁先改

| 场景 | 先改者 | 等待者 |
| --- | --- | --- |
| schema 字段与表单保存逻辑同时变化 | Schema 整合 Agent | 表单 Agent、列表 Agent、测试 Agent |
| 新增 Swift 文件并接入 target | 工程整合 Agent | 功能 Agent、测试 Agent |
| 公共选择类型被服务和视图同时使用 | 公共接口整合 Agent | 服务 Agent、视图 Agent |
| 公共契约清单与业务实现同时变化 | 公共接口整合 Agent | Schema Agent、服务 Agent、UI Agent、测试 Agent |
| 共享组件 API 被多个页面使用 | 组件整合 Agent | 业务页面 Agent |
| 测试 target 与功能文件同时变化 | 工程/测试整合 Agent | 功能 Agent |

## 谁只读

以下情况必须只读等待：

- 其他 Agent 已登记修改同一文件。
- `ACTIVE_AGENT_TASKS.md` 已显示同一文件、模块、父级目录 glob 或子路径被占用。
- 其他 Agent 已登记修改同一公共接口或 schema。
- 自己的开工登记或完成审查不符合 `AGENT_SUBMISSION_PROTOCOL.md`。
- 自己的 diff、patch 或完成审查未通过 `AGENT_DIFF_REVIEW_PROTOCOL.md`。
- 自己的任务命中 `CURRENT_COORDINATION_DECISIONS.md` 中的等待者或只读范围。
- 冻结区尚未指定负责人。
- `bash Scripts/audit_agent_registry.sh` 仍有 BLOCKING。
- 目标分支未同步最新 `main`。

## 谁负责最终整合

最终整合者必须满足：

- 在 `AGENT_CHANGE_REGISTRY.md` 中被指定为整合 Agent。
- 持有冻结区文件所有权。
- 提交完成审查，列出所有同步影响。
- 运行 `MERGE_GATE_CHECKLIST.md` 中的必要验证。
- 对失败测试、target membership、公共接口兼容性负责。

## 当前项目的已知冲突热点

### 地点来源字段链路

涉及：

- `QuNaEr/Models/TripPlace.swift`
- `QuNaEr/ViewModels/PlaceSearchViewModel.swift`
- `QuNaEr/Services/MapLinkParser.swift`
- `QuNaEr/Views/Places/PlaceFormView.swift`
- `QuNaEr.xcodeproj/project.pbxproj`
- `PUBLIC_INTERFACE_CONTRACTS.md`

裁决：

- Schema 整合 Agent 先确认 `sourceURL`、`sourceProvider`、`coordinateSource` 是否进入基线。
- 公共接口整合 Agent 再确认 `PlaceSearchSelection` 契约。
- 公共接口整合 Agent 同步更新 `PUBLIC_INTERFACE_CONTRACTS.md`，作为后续 Agent 的契约源。
- 地图链接整合 Agent 再确认 `MapLinkParser.importPlace(from:)`。
- 表单 Agent 最后接入保存、编辑、显示和错误状态。
- 测试整合 Agent 补齐解析器、表单保存和 schema 回归。

### 分类展示链路

涉及：

- `QuNaEr/Models/Categories.swift`
- `QuNaEr/Views/Places/PlaceFormView.swift`
- `QuNaEr/Views/Places/PlacesListView.swift`
- `QuNaEr/Views/Map/TripMapView.swift`

裁决：

- 分类/API 整合 Agent 先确认 `iconName`、`sortOrder` 是否稳定。
- UI Agent 不得自行改变分类排序或图标。
- enum raw value 不得删除或重命名，除非有迁移方案。

### 工程 target 链路

涉及：

- `QuNaEr.xcodeproj/project.pbxproj`
- 新增 Swift 文件
- `QuNaErTests/**`
- 资源目录

裁决：

- 工程整合 Agent 统一维护 target membership。
- 功能 Agent 不得并行手工编辑 `project.pbxproj`。
- 新增测试必须确认进入 `QuNaErTests` target。

## 冲突报告模板

```text
- 冲突编号：
- 发现者：
- 涉及 Agent：
- 涉及文件：
- 涉及接口 / schema / 配置：
- 冲突类型：合理协作 / 潜在冲突 / 高风险冲突 / BLOCKING
- 当前所有者：
- 必须等待的 Agent：
- 最终整合 Agent：
- 必须同步的信息：
- 必须运行的检查：
- 合并建议：
```

## 解除冲突条件

冲突只有在以下条件全部满足时才能解除：

- 冻结区已指定负责人。
- `ACTIVE_AGENT_TASKS.md` 中的文件占用已同步更新。
- 所有涉及 Agent 已确认谁先改、谁等待、谁只读。
- 公共接口或 schema 已有最终契约。
- 完成审查已提交。
- 审计脚本无相关 BLOCKING。
- 构建、测试和必要静态检查通过。
