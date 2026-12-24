# WhereToGo（玩啥儿 / QuNaEr）

**WhereToGo（玩啥儿）** 是一款本地优先、零第三方依赖的原生 iOS 旅游与摄影同行伴侣 App（iOS 17+，SwiftUI + SwiftData）。围绕「随时发现周边吃玩与摄影机位 → 云端 AI 整理行程自动同步 → 沿途天气/生态/地质/向导模式 → 旅途高效记账分账 → 现场取景辅助」打造完整闭环，视觉采用 @veyo_weiying 蒂芙尼蓝 × 深空石墨极简影调设计体系。

---

## 核心功能亮点

### 1. 实时定位探索与双模式摄影机位（Phase 1）
- **实时 GPS 周边探索**：默认 200 km 本地探索半径，支持景点、美食、咖啡分类筛选；缩放地图至广域视角时动态切换视野搜索并提供「搜此区域」按钮。
- **风光 / 人像双模式机位发现**：融合 MapKit POI、Wikimedia 地理图库与太阳高度角 / 黄金时刻 / 蓝调时刻实时计算（`SolarCalculator`），并提供可展开的景点详情面板（`ExploreSpotDetailSheet`）。
- **私人机位库**：支持从相册导入样片并自动读取 EXIF GPS、焦段与机身参数（`PhotoEXIFService`），按「风光 / 人像」「想去 / 已拍」管理机位。

### 2. 两列 Bento 旅程工作台、多人双视角分账与预算管理（Phase 2 & 3.5 & 6）
- **整齐两列 Bento 模块网格**：行程详情页采用「出行向导（2×2）」+「旅程工作台（2×3）」两列紧凑卡片布局，覆盖天气穿衣、行程向导、沿途生态、地质化石、消费分账、行程地点、行程地图、旅行相册、旅行时间线与旅行笔记，一屏直达。
- **「我的花费 ↔ 团队总计」双视角分账**：支持添加同行成员（`TripMember`）、按人头或自定义分摊（`ExpenseSplit`），自动生成最少转账次数的结算方案（`SplitSettlementService` + `TripSettlementView`）；旅行列表默认聚焦展示个人分摊与个人预算进度，行程看板与消费列表支持随时切换「我的花费」与「团队总计（含人数与人均）」。
- **个人预算编辑**：点击个人预算即可弹出 `TripBudgetEditorSheet` 随时修改金额与币种，内置 `-500 / +500 / +1000`、`按已花+20%` 与 `不设限` 快捷按钮。
- **离线小票 OCR 与 Apple Pay 快捷归账**：基于 Apple Vision 本地文字识别（`ReceiptOCRService`）提取金额与商户；同时提供 `ApplePayExpenseIntent`（AppIntents）与 `ExpenseTriageSheet`，支持配合 iOS 快捷指令实现消费自动入账与智能分类归账。

### 3. 智能出行向导系统：天气穿衣 / 沿途生态 / 地质化石 / 向导模式（Phase 6）
- **沿途天气与穿衣提醒**（`TripWeatherService` + `TripWeatherView`）：优先接入 Apple **WeatherKit**，并在未配置证书时自动回退至 Open-Meteo 免配置实时气象源；按站点展示实时温度、体感、风速、湿度、UV 与 10 日逐日预报（自动高亮行程日），结合温差、风速与降雨概率输出「内层 / 中层 / 外层 / 鞋裤」四层穿搭建议与随身装备提醒，支持一键跳转 Apple 自带「天气」App。
- **沿途生态与物种分布**（`TripEcosystemService` + `TripEcosystemView`）：融合 **iNaturalist** 实时区域观测接口（25 km 半径中文物种统计）与区域生态档案，按行程大区展示路边高频植物树木、鸟类与野生动物（含特有种标识与实拍缩略图）。
- **沿途地质、地貌与化石预警**（`TripGeologyService` + `TripGeologyView`）：融合 **Macrostrat** 地质图斑接口与 **PBDB** 古生物化石数据库，并联动天气系统 3 日降雨概率（≥ 50% 自动升级滑坡/落石预警），提示沿途典型地貌、地质灾害注意项与化石观察点（含保护区禁采提示）。
- **定制化行程向导模式**（`TripGuideService` + `TripGuideModeView`）：基于当前行程各站自动汇总奇异动植物、地貌与化石、已收藏及当地特色美食、人文看点与安全提示，生成可按站勾选的行前预记清单并本地保存进度。

### 4. 分层行程路线预览地图（Phase 6）
- **主线与周边点位分层**（`TripMapView`）：自动区分核心主线站点（交通 / 住宿 / 景点，按序编号并通过 `MKDirections` 绘制真实驾车路线）与周边美食/逛买点位（独立轻量标记，支持一键显隐），底部采用极简拖拽横杠切换地图与路线卡片比例。

### 5. 场景雷达、语音速记与取景小助手（Phase 3 & 4）
- **实时天气与场景雷达**：结合实时天气（`WeatherService`）与太阳光线相位，动态推荐当前时段最适合的探索或拍摄方向（`ContextRadarService` + `ContextRadarSheet`）。
- **语音与自然语言速记**：基于 Apple Speech 框架（`SpeechRecognizerService` + `NaturalLanguageCommandService`），支持口述快速记账、切换探索模式或记录随手备忘。
- **离线构图分析**：基于 Apple Vision 在后台线程检测地平线倾斜角、视觉显著区、人像面部位置与曝光亮度直方图（`FramingCoachService` + `FramingCoachView`），叠加三分线 / 水平参考线 HUD 与光线建议，并可一键存为私人机位。

### 6. 云端 AI 行程同步收件箱与双地图导航（Phase 5）
- **标准化 `WhereToGoTripPackage` JSON v1**：支持剪贴板粘贴、`.json` 文件导入、Markdown 解析与内置 AI 提示词模板（`AITripImportService`），自动通过 Apple MapKit 补全缺失坐标并按同名旅程增量去重合并（不覆盖本地手动账单与照片）。
- **Google Drive 公开文件夹自动同步**：支持 Google Drive 公开文件夹链接、单文件分享链接、GitHub Raw 或私有树莓派 / Cloudflare Tunnel JSON 接口，App 在启动与回到前台时静默检查更新并增量合并（`CloudTripInboxService`），同时提供「手动同步」与下拉刷新兜底。
- **Apple Maps / Google Maps 双地图导航**：全站导航入口统一通过 `MapNavigationService` 调度，默认弹出选择面板（优先唤起 `comgooglemaps://` 原生 App），也可在设置中固定默认地图。

---

## 技术栈（零第三方依赖）

- **UI 与架构**：SwiftUI、Swift Charts、@veyo_weiying 主题配色系统（`AppTheme`）
- **数据与存储**：SwiftData（`Trip`、`TripPlace`、`Expense`、`TripMember`、`ExpenseSplit`、`PhotoEntry`、`NoteEntry`、`PhotoSpot`）、FileManager + `NSCache` 本地影像缓存
- **地图与气象**：MapKit、CoreLocation、WeatherKit（自动回退 Open-Meteo）、双地图 URL Scheme 调度
- **端侧智能与系统集成**：Apple Vision（小票 OCR、地平线与构图显著性分析）、Apple Speech（语音速记）、AppIntents（Apple Pay / 快捷指令自动归账）
- **开放地理与博物接口**：`URLSession` + `CryptoKit`（SHA-256 增量变更检测）、Open-Meteo、Wikimedia Commons、iNaturalist API、Macrostrat API、Paleobiology Database（PBDB）

---

## 本地数据与隐私

- 所有旅程、地点、账单、分账、机位、照片、笔记与向导清单勾选进度默认保存在设备本地 SwiftData、UserDefaults 与 App 沙盒中，无需注册账号。
- 仅在用户主动配置「云端收件箱」链接时，App 才会向用户指定的只读 URL 拉取行程 JSON；个人行程导出文件（`*_WhereToGo.json`）已被 `.gitignore` 排除，不会提交到代码仓库。

---

## 如何运行

- **环境要求**：Xcode 15+，iOS Deployment Target **iOS 17.0+**（建议真机测试定位、相机、语音、快捷指令与地图唤起）
- **运行步骤**：
  1. 用 Xcode 打开 `QuNaEr.xcodeproj`。
  2. 选择 `QuNaEr` scheme 与你的 iPhone 真机（或 iOS 17+ 模拟器）。
  3. 点击 **Run** 编译安装（如需使用 Apple WeatherKit，可在 Signing & Capabilities 中为付费开发者账号开启 WeatherKit；未开启时会自动无缝使用免配置实时气象源）。

---

## 后续规划

- 接入树莓派 / Cloudflare Tunnel 私有同步接口与双向备份。
- 扩展多币种实时汇率自动换算与行程支出统计维度。
- 补充端到端 UI 自动化测试与更多离线摄影机位标签体系。
