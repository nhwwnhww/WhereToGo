# WhereToGo（玩啥儿 / QuNaEr）

**WhereToGo（玩啥儿）** 是一款本地优先、零第三方依赖的原生 iOS 旅游与摄影同行伴侣 App（iOS 17+，SwiftUI + SwiftData）。围绕「随时发现周边吃玩与摄影机位 → 云端 AI 整理行程自动同步 → 旅途高效记账分账 → 现场取景辅助」打造完整闭环，视觉采用 @veyo_weiying 蒂芙尼蓝 × 深空石墨极简影调设计体系。

---

## 核心功能亮点

### 1. 实时定位探索与双模式摄影机位（Phase 1）
- **实时 GPS 周边探索**：默认 200 km 本地探索半径，支持景点、美食、咖啡分类筛选；缩放地图至广域视角时动态切换视野搜索并提供「搜此区域」按钮。
- **风光 / 人像双模式机位发现**：融合 MapKit POI、Wikimedia 地理图库与太阳高度角 / 黄金时刻 / 蓝调时刻实时计算（`SolarCalculator`），并提供可展开的景点详情面板（`ExploreSpotDetailSheet`）。
- **私人机位库**：支持从相册导入样片并自动读取 EXIF GPS、焦段与机身参数（`PhotoEXIFService`），按「风光 / 人像」「想去 / 已拍」管理机位。

### 2. 旅行工作台、多人分账与离线小票 OCR（Phase 2 & 3.5）
- **杂志感旅行工作台**：重新设计的旅程封面卡、预算三列仪表与非对称 Bento 模块网格（行程地点、行程地图、旅行相册、时间线、笔记与消费分账）。
- **多人 AA / 拼车分账**：支持添加同行成员（`TripMember`）、按人头或自定义分摊（`ExpenseSplit`），自动生成最少转账次数的结算方案（`SplitSettlementService` + `TripSettlementView`）。
- **离线小票识别**：基于 Apple Vision 本地文字识别（`ReceiptOCRService`），拍照或选图自动提取消费金额与商户信息；支持按日分组统计、场景快捷模板与 CSV 导出。

### 3. 场景雷达与语音速记助手（Phase 3）
- **实时天气与场景雷达**：结合 Open-Meteo 实时天气（`WeatherService`）与当前太阳光线相位，动态推荐当前时段最适合的探索或拍摄方向（`ContextRadarService` + `ContextRadarSheet`）。
- **语音与自然语言速记**：基于 Apple Speech 框架（`SpeechRecognizerService` + `NaturalLanguageCommandService`），支持口述快速记账、切换探索模式或记录随手备忘。

### 4. 取景小助手（Phase 4）
- **离线构图分析**：基于 Apple Vision 在后台线程检测地平线倾斜角、视觉显著区、人像面部位置与曝光亮度直方图（`FramingCoachService` + `FramingCoachView`），叠加三分线 / 水平参考线 HUD 与光线天气建议，并可一键存为私人机位。

### 5. 云端 AI 行程同步收件箱（Phase 5A & 5B）
- **标准化 `WhereToGoTripPackage` JSON v1**：支持剪贴板粘贴、`.json` 文件导入、Markdown 解析与内置 AI 提示词模板（`AITripImportService`），自动通过 Apple MapKit 补全缺失坐标并按同名旅程增量去重合并（不覆盖本地手动账单与照片）。
- **Google Drive 公开文件夹自动同步**：在「云端收件箱」贴入 Google Drive 公开文件夹链接（`/drive/folders/...`）、单文件分享链接、GitHub Raw 或私有树莓派 / Cloudflare Tunnel JSON 接口，App 会在**启动与回到前台时自动静默检查更新并增量合并**（`CloudTripInboxService`）。
- **显式状态与手动兜底**：旅行列表页与单段旅程详情页均提供「已接入云端」状态标识、「手动同步」按钮与下拉强制刷新，兼顾后台自动同步与即时手动更新。

### 6. Apple Maps / Google Maps 双地图导航
- 全站所有导航入口（探索卡片、详情弹窗、场景雷达、行程地图、地点详情、机位库）统一通过 `MapNavigationService` 调度。
- 默认弹出原生底部选择面板，自由选择 **Apple Maps** 或 **Google Maps**（优先直连 `comgooglemaps://` 原生 App，未安装时自动回退至网页导航），也可在「设置 → 偏好设置 → 导航地图」中固定默认地图。

---

## 技术栈（零第三方依赖）

- **UI 与架构**：SwiftUI、Swift Charts、@veyo_weiying 主题配色系统（`AppTheme`）
- **数据与存储**：SwiftData（`Trip`、`TripPlace`、`Expense`、`TripMember`、`ExpenseSplit`、`PhotoEntry`、`NoteEntry`、`PhotoSpot`）、FileManager + `NSCache` 本地影像缓存
- **地图与定位**：MapKit、CoreLocation、双地图 URL Scheme 调度
- **端侧智能**：Apple Vision（小票 OCR、地平线与构图显著性分析）、Apple Speech（语音速记）
- **网络与云端同步**：`URLSession` + `CryptoKit`（SHA-256 增量变更检测）、Open-Meteo、Wikimedia Commons

---

## 本地数据与隐私

- 所有旅程、地点、账单、分账、机位、照片与笔记默认保存在设备本地 SwiftData 与 App 沙盒中，无需注册账号。
- 仅在用户主动配置「云端收件箱」链接时，App 才会向用户指定的只读 URL 拉取行程 JSON；个人行程导出文件（`*_WhereToGo.json`）已被 `.gitignore` 排除，不会提交到代码仓库。

---

## 如何运行

- **环境要求**：Xcode 15+，iOS Deployment Target **iOS 17.0+**（建议真机测试定位、相机、语音与地图唤起）
- **运行步骤**：
  1. 用 Xcode 打开 `QuNaEr.xcodeproj`。
  2. 选择 `QuNaEr` scheme 与你的 iPhone 真机（或 iOS 17+ 模拟器）。
  3. 点击 **Run** 编译安装（如更换图标或启动页后 iOS 缓存旧图，先在设备上删除旧版 App 再重新运行即可）。

---

## 后续规划

- 接入树莓派 / Cloudflare Tunnel 私有同步接口与双向备份。
- 扩展多币种实时汇率自动换算与行程支出统计维度。
- 补充端到端 UI 自动化测试与更多离线摄影机位标签体系。
