import CryptoKit
import Foundation
import SwiftData

struct CloudInboxConfig: Equatable {
    var inboxURLString: String
    var bearerToken: String
    var autoCheckOnLaunch: Bool

    var isConfigured: Bool {
        !inboxURLString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

struct CloudInboxEnvelope: Codable {
    var trips: [WhereToGoTripPackage]
}

struct CloudInboxFetchResult {
    let packages: [WhereToGoTripPackage]
    let contentHash: String
    let isNewSinceLastSync: Bool
    let scannedFileCount: Int
    let isFolderSource: Bool
}

struct CloudAutoSyncOutcome: Equatable {
    let syncedTripNames: [String]
    let scannedFileCount: Int

    var bannerText: String {
        if syncedTripNames.count == 1, let first = syncedTripNames.first {
            return "已自动同步云端更新 · \(first)"
        }
        return "已自动同步云端 \(syncedTripNames.count) 段行程"
    }
}

enum CloudInboxError: LocalizedError {
    case notConfigured
    case invalidURL
    case httpError(Int)
    case emptyFolder
    case invalidPayload

    var errorDescription: String? {
        switch self {
        case .notConfigured:
            "请先填入云端行程链接（支持 Google Drive 文件夹/单文件分享链接、GitHub Raw 或个人服务器 JSON 接口）。"
        case .invalidURL:
            "云端链接格式无效，请检查是否以 https:// 或 http:// 开头。"
        case .httpError(let code):
            "云端拉取失败（HTTP \(code)），请检查链接权限或鉴权 Token。"
        case .emptyFolder:
            "在 Google Drive 文件夹里没有发现可导入的行程 JSON（请确认文件夹已设为「知道链接的任何人可查看」，并且里面已放入 .json 文件）。"
        case .invalidPayload:
            "云端返回的内容不是合法的 WhereToGo 行程 JSON（如果是 Google Drive，请确认权限已设为「知道链接的任何人可查看」）。"
        }
    }
}

/// Phase 5B：云端行程收件箱同步服务
/// 支持：
/// 1. Google Drive 公开文件夹链接（/drive/folders/<ID>）自动扫描并批量拉取文件夹内所有 .json 行程包
/// 2. Google Drive 单文件分享链接（/file/d/<ID>/view）自动转直链下载
/// 3. GitHub Raw / 树莓派 / Cloudflare Tunnel JSON 接口
enum CloudTripInboxService {
    private static let urlKey = "qunaer.cloudInbox.url"
    private static let tokenKey = "qunaer.cloudInbox.bearerToken"
    private static let autoCheckKey = "qunaer.cloudInbox.autoCheck"
    private static let lastHashKey = "qunaer.cloudInbox.lastHash"
    private static let lastSyncedAtKey = "qunaer.cloudInbox.lastSyncedAt"

    static func loadConfig() -> CloudInboxConfig {
        let defaults = UserDefaults.standard
        return CloudInboxConfig(
            inboxURLString: defaults.string(forKey: urlKey) ?? "",
            bearerToken: defaults.string(forKey: tokenKey) ?? "",
            autoCheckOnLaunch: defaults.object(forKey: autoCheckKey) as? Bool ?? true
        )
    }

    static func saveConfig(_ config: CloudInboxConfig) {
        let defaults = UserDefaults.standard
        defaults.set(config.inboxURLString.trimmingCharacters(in: .whitespacesAndNewlines), forKey: urlKey)
        defaults.set(config.bearerToken.trimmingCharacters(in: .whitespacesAndNewlines), forKey: tokenKey)
        defaults.set(config.autoCheckOnLaunch, forKey: autoCheckKey)
    }

    static var lastSyncedAt: Date? {
        UserDefaults.standard.object(forKey: lastSyncedAtKey) as? Date
    }

    static func markSynced(hash: String) {
        UserDefaults.standard.set(hash, forKey: lastHashKey)
        UserDefaults.standard.set(Date(), forKey: lastSyncedAtKey)
    }

    /// 识别 Google Drive 文件夹链接并提取 folderID（支持 /drive/folders/<ID>、/drive/u/0/folders/<ID>、/embeddedfolderview?id=<ID>）。
    static func googleDriveFolderID(from rawString: String) -> String? {
        let trimmed = rawString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              let host = url.host?.lowercased(),
              host.contains("drive.google.com") else {
            return nil
        }

        let comps = url.pathComponents
        if let foldersIdx = comps.firstIndex(of: "folders"), foldersIdx + 1 < comps.count {
            let candidate = comps[foldersIdx + 1]
            if !candidate.isEmpty && candidate != "/" {
                return candidate
            }
        }

        if url.path.lowercased().contains("embeddedfolderview"),
           let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
           let id = items.first(where: { $0.name == "id" })?.value,
           !id.isEmpty {
            return id
        }

        return nil
    }

    /// 构造 Google Drive 单文件直链下载 URL。
    private static func googleDriveDirectDownloadURL(fileID: String) -> URL? {
        var builder = URLComponents()
        builder.scheme = "https"
        builder.host = "drive.google.com"
        builder.path = "/uc"
        builder.queryItems = [
            URLQueryItem(name: "export", value: "download"),
            URLQueryItem(name: "id", value: fileID)
        ]
        return builder.url
    }

    /// 将常见的 Google Drive 单文件分享链接自动转为可直接下载 JSON 的链接；普通 API / Raw 链接原样保留。
    static func normalizedDownloadURL(from rawString: String) -> URL? {
        let trimmed = rawString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let url = URL(string: trimmed) else { return nil }

        if let host = url.host?.lowercased(), host.contains("drive.google.com") {
            let comps = url.pathComponents
            if let dIndex = comps.firstIndex(of: "d"), dIndex + 1 < comps.count {
                return googleDriveDirectDownloadURL(fileID: comps[dIndex + 1])
            }
        }

        return url
    }

    static func fetchInbox(config: CloudInboxConfig? = nil) async throws -> CloudInboxFetchResult {
        let active = config ?? loadConfig()
        guard active.isConfigured else { throw CloudInboxError.notConfigured }

        // 优先走 Google Drive 公开文件夹自动扫描
        if let folderID = googleDriveFolderID(from: active.inboxURLString) {
            return try await fetchGoogleDriveFolder(folderID: folderID)
        }

        // 单文件 / 普通 JSON 接口
        guard let url = normalizedDownloadURL(from: active.inboxURLString) else {
            throw CloudInboxError.invalidURL
        }

        let data = try await downloadData(from: url, bearerToken: active.bearerToken)
        let packages = parsePackages(from: data)
        guard !packages.isEmpty else {
            throw CloudInboxError.invalidPayload
        }

        let digest = sha256Hex(data)
        let lastHash = UserDefaults.standard.string(forKey: lastHashKey)
        return CloudInboxFetchResult(
            packages: packages,
            contentHash: digest,
            isNewSinceLastSync: digest != lastHash,
            scannedFileCount: 1,
            isFolderSource: false
        )
    }

    // MARK: - Google Drive 公开文件夹扫描与批量抓取

    private struct DriveFolderEntry {
        let fileID: String
        let title: String?
    }

    private static func fetchGoogleDriveFolder(folderID: String) async throws -> CloudInboxFetchResult {
        var builder = URLComponents()
        builder.scheme = "https"
        builder.host = "drive.google.com"
        builder.path = "/embeddedfolderview"
        builder.queryItems = [URLQueryItem(name: "id", value: folderID)]

        guard let listURL = builder.url else { throw CloudInboxError.invalidURL }
        let htmlData = try await downloadData(from: listURL, bearerToken: "")
        guard let html = String(data: htmlData, encoding: .utf8), !html.isEmpty else {
            throw CloudInboxError.emptyFolder
        }

        let allEntries = extractDriveFolderEntries(from: html)
        guard !allEntries.isEmpty else {
            throw CloudInboxError.emptyFolder
        }

        // 优先抓取文件名以 .json 结尾的文件；若 HTML 结构不含标题，则尝试解析前 20 个文件
        let jsonEntries = allEntries.filter { entry in
            guard let title = entry.title?.lowercased() else { return false }
            return title.hasSuffix(".json") || title.hasSuffix(".txt") || title.hasSuffix(".md")
        }
        let targetEntries = (jsonEntries.isEmpty ? Array(allEntries.prefix(20)) : jsonEntries)
            .sorted { $0.fileID < $1.fileID }

        var allPackages: [WhereToGoTripPackage] = []
        var combinedHashInput = Data()
        var validFileCount = 0

        for entry in targetEntries {
            guard let fileURL = googleDriveDirectDownloadURL(fileID: entry.fileID) else { continue }
            guard let fileData = try? await downloadData(from: fileURL, bearerToken: "") else { continue }
            let parsed = parsePackages(from: fileData)
            if !parsed.isEmpty {
                validFileCount += 1
                allPackages.append(contentsOf: parsed)
                if let idBytes = entry.fileID.data(using: .utf8) {
                    combinedHashInput.append(idBytes)
                }
                combinedHashInput.append(fileData)
            }
        }

        guard !allPackages.isEmpty else {
            throw CloudInboxError.emptyFolder
        }

        let digest = sha256Hex(combinedHashInput)
        let lastHash = UserDefaults.standard.string(forKey: lastHashKey)
        return CloudInboxFetchResult(
            packages: allPackages,
            contentHash: digest,
            isNewSinceLastSync: digest != lastHash,
            scannedFileCount: validFileCount,
            isFolderSource: true
        )
    }

    private static func extractDriveFolderEntries(from html: String) -> [DriveFolderEntry] {
        var entriesByID: [String: DriveFolderEntry] = [:]

        // 1) 精确匹配 embeddedfolderview 里的 entry 区块（id="entry-<FILE_ID>" + flip-entry-title）
        let blockPattern = #"id="entry-([A-Za-z0-9_-]{12,})"[\s\S]{0,1200}?flip-entry-title[^>]*>([^<]+)<"#
        if let regex = try? NSRegularExpression(pattern: blockPattern, options: []) {
            let ns = html as NSString
            let matches = regex.matches(in: html, range: NSRange(location: 0, length: ns.length))
            for match in matches where match.numberOfRanges >= 3 {
                let fileID = ns.substring(with: match.range(at: 1))
                let title = ns.substring(with: match.range(at: 2))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                entriesByID[fileID] = DriveFolderEntry(fileID: fileID, title: title)
            }
        }

        // 2) 兜底提取所有 /file/d/<FILE_ID> 链接，防止页面 DOM 微调导致漏检
        let linkPattern = #"/file/d/([A-Za-z0-9_-]{15,})"#
        if let regex = try? NSRegularExpression(pattern: linkPattern, options: []) {
            let ns = html as NSString
            let matches = regex.matches(in: html, range: NSRange(location: 0, length: ns.length))
            for match in matches where match.numberOfRanges >= 2 {
                let fileID = ns.substring(with: match.range(at: 1))
                if entriesByID[fileID] == nil {
                    entriesByID[fileID] = DriveFolderEntry(fileID: fileID, title: nil)
                }
            }
        }

        return Array(entriesByID.values)
    }

    // MARK: - 网络与解析辅助

    private static func downloadData(from url: URL, bearerToken: String) async throws -> Data {
        var request = URLRequest(url: url)
        request.timeoutInterval = 18
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue(
            "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1",
            forHTTPHeaderField: "User-Agent"
        )
        if !bearerToken.isEmpty {
            request.setValue("Bearer \(bearerToken)", forHTTPHeaderField: "Authorization")
        }

        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw CloudInboxError.httpError(http.statusCode)
        }
        return data
    }

    private static func parsePackages(from data: Data) -> [WhereToGoTripPackage] {
        guard let rawText = String(data: data, encoding: .utf8),
              !rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return []
        }

        if let envelope = try? JSONDecoder().decode(CloudInboxEnvelope.self, from: data),
           !envelope.trips.isEmpty {
            return envelope.trips
        }
        if let single = try? AITripImportService.parsePackage(from: rawText) {
            return [single]
        }
        return []
    }

    private static func sha256Hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    // MARK: - 上线自动静默同步（启动 / 回到前台 / 下拉刷新）

    @MainActor
    private static var lastAutoCheckAt: Date?
    @MainActor
    private static var isAutoSyncRunning = false

    /// 上线（启动或回到前台）自动检查云端收件箱；如检测到新版本，自动按旅程名增量合并并落库。
    @MainActor
    static func syncIfNeeded(
        in modelContext: ModelContext,
        force: Bool = false
    ) async -> CloudAutoSyncOutcome? {
        let config = loadConfig()
        guard config.isConfigured else { return nil }
        guard force || config.autoCheckOnLaunch else { return nil }
        guard !isAutoSyncRunning else { return nil }

        if !force, let last = lastAutoCheckAt, Date().timeIntervalSince(last) < 25 {
            return nil
        }

        isAutoSyncRunning = true
        lastAutoCheckAt = Date()
        defer { isAutoSyncRunning = false }

        do {
            let result = try await fetchInbox(config: config)
            guard force || result.isNewSinceLastSync else { return nil }

            let existingTrips = (try? modelContext.fetch(FetchDescriptor<Trip>())) ?? []
            var syncedNames: [String] = []

            for pkg in result.packages {
                let key = pkg.trip.name.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
                let matched = existingTrips.first {
                    $0.name.lowercased().trimmingCharacters(in: .whitespacesAndNewlines) == key
                }
                let summary = try await AITripImportService.importPackage(
                    pkg,
                    mergeInto: matched,
                    autoGeocode: true,
                    in: modelContext
                )
                syncedNames.append(summary.trip.name)
            }

            markSynced(hash: result.contentHash)
            guard !syncedNames.isEmpty else { return nil }
            return CloudAutoSyncOutcome(
                syncedTripNames: syncedNames,
                scannedFileCount: result.scannedFileCount
            )
        } catch {
            return nil
        }
    }

    /// 手动点击「同步」时立即强制拉取云端并增量合并（不受防抖限制，并返回明确状态文案）。
    @MainActor
    static func manualSyncNow(in modelContext: ModelContext) async throws -> (syncedCount: Int, wasUpdated: Bool) {
        let config = loadConfig()
        guard config.isConfigured else { throw CloudInboxError.notConfigured }

        isAutoSyncRunning = true
        lastAutoCheckAt = Date()
        defer { isAutoSyncRunning = false }

        let result = try await fetchInbox(config: config)
        let existingTrips = (try? modelContext.fetch(FetchDescriptor<Trip>())) ?? []
        var syncedCount = 0

        for pkg in result.packages {
            let key = pkg.trip.name.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
            let matched = existingTrips.first {
                $0.name.lowercased().trimmingCharacters(in: .whitespacesAndNewlines) == key
            }
            _ = try await AITripImportService.importPackage(
                pkg,
                mergeInto: matched,
                autoGeocode: true,
                in: modelContext
            )
            syncedCount += 1
        }

        markSynced(hash: result.contentHash)
        return (syncedCount: syncedCount, wasUpdated: result.isNewSinceLastSync)
    }
}
