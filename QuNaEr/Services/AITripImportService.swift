import CoreLocation
import Foundation
import MapKit
import SwiftData

// MARK: - WhereToGoTripPackage 标准交换协议 (v1)

struct WhereToGoTripPackage: Codable {
    var schemaVersion: Int?
    var trip: ImportedTripMeta
    var members: [String]?
    var places: [ImportedPlace]?
    var photoSpots: [ImportedPhotoSpot]?
    var notes: [ImportedNote]?
    var expenses: [ImportedExpense]?
}

struct ImportedTripMeta: Codable {
    var name: String
    var destination: String
    var startDate: String // YYYY-MM-DD
    var endDate: String   // YYYY-MM-DD
    var budget: Double?
    var currencyCode: String?
}

struct ImportedPlace: Codable, Identifiable {
    var id: String { "\(name)-\(visitDate ?? "")" }
    var name: String
    var category: String? // attraction, restaurant, hotel, transport, shopping, other
    var address: String?
    var latitude: Double?
    var longitude: Double?
    var visitDate: String? // YYYY-MM-DD
    var notes: String?
}

struct ImportedPhotoSpot: Codable, Identifiable {
    var id: String { name }
    var name: String
    var mode: String? // landscape, portrait, both
    var latitude: Double?
    var longitude: Double?
    var address: String?
    var bestLightHint: String?
    var notes: String?
}

struct ImportedNote: Codable, Identifiable {
    var id: String { title }
    var title: String
    var content: String
}

struct ImportedExpense: Codable, Identifiable {
    var id: String { "\(title)-\(amount)-\(date ?? "")" }
    var title: String
    var amount: Double
    var currencyCode: String?
    var category: String? // transport, fuel, accommodation, food, ticket, shopping, other
    var date: String?
    var splitMode: String? // personal, equal
    var splitCount: Int?
    var notes: String?
}

enum AITripImportError: LocalizedError {
    case emptyInput
    case invalidFormat

    var errorDescription: String? {
        switch self {
        case .emptyInput:
            "请先粘贴 AI 生成的行程 JSON 或选择 .json 行程文件。"
        case .invalidFormat:
            "未能识别行程内容，请确认粘贴的是标准 WhereToGo JSON 或包含清晰标题与地点的行程文本。"
        }
    }
}

struct AITripImportSummary {
    let trip: Trip
    let addedPlaces: Int
    let addedPhotoSpots: Int
    let addedNotes: Int
    let addedExpenses: Int
    let addedMembers: Int
    let geocodedCount: Int
}

enum AITripImportService {
    /// 供用户一键复制发给云端 AI（Gemini / Claude / GPT）的标准化输出提示词
    static let aiPromptTemplate = """
    请把我这段旅行的行程、住宿、交通、必去景点、摄影机位、行李清单和备忘整理成一个 JSON 代码块（仅输出合法 JSON，严格使用以下结构）：
    ```json
    {
      "schemaVersion": 1,
      "trip": {
        "name": "塔斯马尼亚环岛自驾",
        "destination": "Tasmania, Australia",
        "startDate": "2026-12-25",
        "endDate": "2027-01-02",
        "budget": 3000,
        "currencyCode": "AUD"
      },
      "members": ["我", "旅伴A", "旅伴B"],
      "places": [
        {
          "name": "Travelodge Hotel Hobart",
          "category": "hotel",
          "address": "167 Macquarie St, Hobart TAS",
          "latitude": -42.8832,
          "longitude": 147.3257,
          "visitDate": "2026-12-25",
          "notes": "含早餐，次日 07:30 退房赶船"
        }
      ],
      "photoSpots": [
        {
          "name": "The Nut 观景台",
          "mode": "landscape",
          "latitude": -40.7618,
          "longitude": 145.3016,
          "address": "Stanley TAS",
          "bestLightHint": "傍晚黄金时刻顺侧光俯拍半岛海岸线",
          "notes": "推荐 24-70mm 广角"
        }
      ],
      "notes": [
        {
          "title": "行前证件与行李清单",
          "content": "- 护照\\n- 驾照原件与翻译件"
        }
      ],
      "expenses": [
        {
          "title": "玛丽亚岛往返船票",
          "amount": 55,
          "currencyCode": "AUD",
          "category": "ticket",
          "date": "2026-12-26",
          "notes": "已预订"
        }
      ]
    }
    ```
    category 可选值：places 为 attraction/restaurant/hotel/transport/shopping/other；expenses 为 transport/fuel/accommodation/food/ticket/shopping/other；photoSpots 的 mode 为 landscape/portrait/both。
    """

    // MARK: - 解析入口（支持纯 JSON、Markdown 代码块包裹 JSON、以及纯文本兜底）

    static func parsePackage(from rawText: String) throws -> WhereToGoTripPackage {
        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw AITripImportError.emptyInput }

        // 1. 优先提取 JSON 对象块
        if let jsonCandidate = extractJSONObject(from: trimmed),
           let data = jsonCandidate.data(using: .utf8),
           let decoded = try? JSONDecoder().decode(WhereToGoTripPackage.self, from: data) {
            return decoded
        }

        // 2. 兜底：启发式解析 AI 纯文本 / Markdown 行程
        if let heuristic = parseMarkdownFallback(trimmed) {
            return heuristic
        }

        throw AITripImportError.invalidFormat
    }

    private static func extractJSONObject(from text: String) -> String? {
        // 先剥离 ```json ... ``` 代码块
        if let fenceStart = text.range(of: "```"),
           let afterFence = text[fenceStart.upperBound...].firstIndex(of: "\n") {
            let body = text[text.index(after: afterFence)...]
            if let fenceEnd = body.range(of: "```") {
                let inner = String(body[..<fenceEnd.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
                if inner.first == "{" && inner.last == "}" {
                    return inner
                }
            }
        }

        // 否则寻找最外层 { ... }
        guard let firstBrace = text.firstIndex(of: "{"),
              let lastBrace = text.lastIndex(of: "}"),
              firstBrace < lastBrace else {
            return nil
        }
        return String(text[firstBrace...lastBrace])
    }

    private static func parseMarkdownFallback(_ text: String) -> WhereToGoTripPackage? {
        let lines = text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        guard lines.count >= 2 else { return nil }

        let firstHeading = lines.first(where: { $0.hasPrefix("#") })?
            .trimmingCharacters(in: CharacterSet(charactersIn: "# "))
            ?? lines.first
            ?? "AI 导入旅行"

        let bullets = lines.filter { $0.hasPrefix("- ") || $0.hasPrefix("* ") || $0.hasPrefix("• ") }
        var places: [ImportedPlace] = []
        for bullet in bullets.prefix(20) {
            let clean = bullet.dropFirst(2).trimmingCharacters(in: .whitespacesAndNewlines)
            guard clean.count >= 2, clean.count <= 60 else { continue }
            let lower = clean.lowercased()
            let cat: String
            if lower.contains("hotel") || lower.contains("airbnb") || lower.contains("lodge") || lower.contains("酒店") || lower.contains("民宿") {
                cat = "hotel"
            } else if lower.contains("ferry") || lower.contains("airport") || lower.contains("flight") || lower.contains("租车") || lower.contains("航班") {
                cat = "transport"
            } else if lower.contains("restaurant") || lower.contains("cafe") || lower.contains("餐厅") || lower.contains("美食") {
                cat = "restaurant"
            } else {
                cat = "attraction"
            }
            places.append(ImportedPlace(name: clean, category: cat, address: nil, latitude: nil, longitude: nil, visitDate: nil, notes: nil))
        }

        let today = formatISODate(.now)
        let weekLater = formatISODate(Calendar.current.date(byAdding: .day, value: 6, to: .now) ?? .now)

        return WhereToGoTripPackage(
            schemaVersion: 1,
            trip: ImportedTripMeta(
                name: String(firstHeading.prefix(36)),
                destination: "",
                startDate: today,
                endDate: weekLater,
                budget: nil,
                currencyCode: "AUD"
            ),
            members: nil,
            places: places,
            photoSpots: nil,
            notes: [ImportedNote(title: "AI 原始行程整理", content: text)],
            expenses: nil
        )
    }

    // MARK: - 缺失坐标批量自动地理编码（MapKit）

    static func enrichMissingCoordinates(for package: WhereToGoTripPackage) async -> (package: WhereToGoTripPackage, geocodedCount: Int) {
        var updated = package
        var geocodedCount = 0
        let regionHint = package.trip.destination

        if var places = updated.places {
            for idx in places.indices {
                if places[idx].latitude == nil || places[idx].longitude == nil {
                    let query = [places[idx].name, places[idx].address, regionHint]
                        .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
                        .filter { !$0.isEmpty }
                        .joined(separator: ", ")
                    if let coord = await geocodeFirstCoordinate(query: query) {
                        places[idx].latitude = coord.latitude
                        places[idx].longitude = coord.longitude
                        geocodedCount += 1
                    }
                }
            }
            updated.places = places
        }

        if var spots = updated.photoSpots {
            for idx in spots.indices {
                if spots[idx].latitude == nil || spots[idx].longitude == nil {
                    let query = [spots[idx].name, spots[idx].address, regionHint]
                        .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
                        .filter { !$0.isEmpty }
                        .joined(separator: ", ")
                    if let coord = await geocodeFirstCoordinate(query: query) {
                        spots[idx].latitude = coord.latitude
                        spots[idx].longitude = coord.longitude
                        geocodedCount += 1
                    }
                }
            }
            updated.photoSpots = spots
        }

        return (updated, geocodedCount)
    }

    private static func geocodeFirstCoordinate(query: String) async -> CLLocationCoordinate2D? {
        guard !query.isEmpty else { return nil }
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = query
        guard let response = try? await MKLocalSearch(request: request).start(),
              let coord = response.mapItems.first?.placemark.coordinate,
              CLLocationCoordinate2DIsValid(coord) else {
            return nil
        }
        return coord
    }

    // MARK: - 落库到 SwiftData（支持新建或增量合并）

    @MainActor
    static func importPackage(
        _ package: WhereToGoTripPackage,
        mergeInto existingTrip: Trip?,
        autoGeocode: Bool,
        in modelContext: ModelContext
    ) async throws -> AITripImportSummary {
        let finalPackage: WhereToGoTripPackage
        let geocodedCount: Int
        if autoGeocode {
            let enriched = await enrichMissingCoordinates(for: package)
            finalPackage = enriched.package
            geocodedCount = enriched.geocodedCount
        } else {
            finalPackage = package
            geocodedCount = 0
        }

        let currency = (finalPackage.trip.currencyCode?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()).flatMap { $0.isEmpty ? nil : $0 } ?? "AUD"
        let startDate = parseISODate(finalPackage.trip.startDate) ?? .now
        let endDate = parseISODate(finalPackage.trip.endDate) ?? startDate
        let budgetMinor = finalPackage.trip.budget.map {
            AppTheme.Currency.minorUnits(from: Decimal($0), currencyCode: currency)
        } ?? 0

        let targetTrip: Trip
        if let existingTrip {
            targetTrip = existingTrip
            if targetTrip.budgetMinorUnits == 0 && budgetMinor > 0 {
                targetTrip.budgetMinorUnits = budgetMinor
            }
            if targetTrip.destination.isEmpty && !finalPackage.trip.destination.isEmpty {
                targetTrip.destination = finalPackage.trip.destination
            }
            targetTrip.updatedAt = .now
        } else {
            let created = Trip(
                name: finalPackage.trip.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "AI 导入旅行" : finalPackage.trip.name,
                destination: finalPackage.trip.destination,
                startDate: startDate,
                endDate: max(startDate, endDate),
                budgetMinorUnits: budgetMinor,
                currencyCode: currency
            )
            modelContext.insert(created)
            targetTrip = created
        }

        // 1. 增量导入地点（按名称去重）
        var existingPlaceNames = Set(targetTrip.places.map { $0.name.lowercased().trimmingCharacters(in: .whitespacesAndNewlines) })
        var addedPlaces = 0
        for item in finalPackage.places ?? [] {
            let key = item.name.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
            guard !key.isEmpty, !existingPlaceNames.contains(key) else { continue }
            existingPlaceNames.insert(key)

            let place = TripPlace(
                name: item.name,
                category: mapPlaceCategory(item.category),
                address: item.address ?? "",
                latitude: item.latitude,
                longitude: item.longitude,
                visitDate: item.visitDate.flatMap(parseISODate),
                notes: item.notes ?? "",
                sourceProvider: "Cloud AI Import",
                coordinateSource: item.latitude != nil ? "AI / MapKit" : nil
            )
            targetTrip.places.append(place)
            addedPlaces += 1
        }

        // 2. 增量导入摄影机位到全局 PhotoSpot 库并关联 tripID
        let existingSpots = (try? modelContext.fetch(FetchDescriptor<PhotoSpot>())) ?? []
        var existingSpotNames = Set(existingSpots.map { $0.name.lowercased().trimmingCharacters(in: .whitespacesAndNewlines) })
        var addedPhotoSpots = 0
        for item in finalPackage.photoSpots ?? [] {
            let key = item.name.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
            guard !key.isEmpty, !existingSpotNames.contains(key),
                  let lat = item.latitude, let lon = item.longitude else { continue }
            existingSpotNames.insert(key)

            let spot = PhotoSpot(
                name: item.name,
                mode: mapSpotMode(item.mode),
                status: .wantToGo,
                latitude: lat,
                longitude: lon,
                address: item.address ?? "",
                bestLightHint: item.bestLightHint ?? "",
                notes: item.notes ?? "",
                sourceProvider: "Cloud AI Import",
                tripID: targetTrip.id
            )
            modelContext.insert(spot)
            addedPhotoSpots += 1
        }

        // 3. 增量导入笔记/清单
        var existingNoteTitles = Set(targetTrip.notes.map { $0.title.lowercased().trimmingCharacters(in: .whitespacesAndNewlines) })
        var addedNotes = 0
        for item in finalPackage.notes ?? [] {
            let key = item.title.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
            guard !key.isEmpty, !existingNoteTitles.contains(key) else { continue }
            existingNoteTitles.insert(key)

            let note = NoteEntry(title: item.title, content: item.content)
            targetTrip.notes.append(note)
            addedNotes += 1
        }

        // 4. 增量导入同行成员（先导入成员，便于随后为团队账单自动建立 AA 分账记录）
        let tripUUID = targetTrip.id
        var tripMembers = (try? modelContext.fetch(
            FetchDescriptor<TripMember>(predicate: #Predicate { $0.tripID == tripUUID })
        )) ?? []
        let hadMembersBefore = !tripMembers.isEmpty
        var existingMemberNames = Set(tripMembers.map { $0.name.lowercased().trimmingCharacters(in: .whitespacesAndNewlines) })
        var addedMembers = 0
        for (idx, rawName) in (finalPackage.members ?? []).enumerated() {
            let trimmed = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
            let key = trimmed.lowercased()
            guard !trimmed.isEmpty, !existingMemberNames.contains(key) else { continue }
            existingMemberNames.insert(key)

            let member = TripMember(
                tripID: tripUUID,
                name: trimmed,
                isSelf: idx == 0 && !hadMembersBefore
            )
            modelContext.insert(member)
            tripMembers.append(member)
            addedMembers += 1
        }

        // 5. 增量导入预付账单，并为标明团队分摊的账单自动补齐 ExpenseSplit 记录
        let existingSplits = (try? modelContext.fetch(
            FetchDescriptor<ExpenseSplit>(predicate: #Predicate { $0.tripID == tripUUID })
        )) ?? []
        var expenseIDsWithSplits = Set(existingSplits.map(\.expenseID))
        var existingExpenseByKey: [String: Expense] = Dictionary(
            targetTrip.expenses.map { ("\($0.title.lowercased())-\($0.amountMinorUnits)", $0) },
            uniquingKeysWith: { first, _ in first }
        )
        var addedExpenses = 0
        let selfMember = tripMembers.first(where: { $0.isSelf }) ?? tripMembers.first

        for item in finalPackage.expenses ?? [] {
            let expCurrency = (item.currencyCode?.uppercased()).flatMap { $0.isEmpty ? nil : $0 } ?? currency
            let minor = AppTheme.Currency.minorUnits(from: Decimal(item.amount), currencyCode: expCurrency)
            let key = "\(item.title.lowercased())-\(minor)"
            guard minor > 0 else { continue }

            let expense: Expense
            if let existing = existingExpenseByKey[key] {
                expense = existing
            } else {
                let created = Expense(
                    title: item.title,
                    amountMinorUnits: minor,
                    currencyCode: expCurrency,
                    category: mapExpenseCategory(item.category),
                    paidAt: item.date.flatMap(parseISODate) ?? startDate,
                    notes: item.notes ?? ""
                )
                targetTrip.expenses.append(created)
                existingExpenseByKey[key] = created
                expense = created
                addedExpenses += 1
            }

            // 自动生成多人 AA 分账（仅当该笔账单尚无分账且声明了 equal / 多人时）
            let wantsEqualSplit = item.splitMode?.lowercased() == "equal" || (item.splitCount ?? 1) > 1
            if wantsEqualSplit, !expenseIDsWithSplits.contains(expense.id), let payer = selfMember, tripMembers.count >= 2 {
                let desiredCount = min(max(item.splitCount ?? tripMembers.count, 2), tripMembers.count)
                let participants = Array(tripMembers.prefix(desiredCount))
                let shares = SplitSettlementService.equalShares(totalMinorUnits: minor, memberIDs: participants.map(\.id))
                for participant in participants {
                    if let share = shares[participant.id] {
                        modelContext.insert(
                            ExpenseSplit(
                                expenseID: expense.id,
                                tripID: tripUUID,
                                payerMemberID: payer.id,
                                memberID: participant.id,
                                shareMinorUnits: share,
                                splitMode: .equal
                            )
                        )
                    }
                }
                expenseIDsWithSplits.insert(expense.id)
            }
        }

        try modelContext.save()

        return AITripImportSummary(
            trip: targetTrip,
            addedPlaces: addedPlaces,
            addedPhotoSpots: addedPhotoSpots,
            addedNotes: addedNotes,
            addedExpenses: addedExpenses,
            addedMembers: addedMembers,
            geocodedCount: geocodedCount
        )
    }

    // MARK: - Helpers

    private static func mapPlaceCategory(_ raw: String?) -> TripPlaceCategory {
        guard let lower = raw?.lowercased().trimmingCharacters(in: .whitespacesAndNewlines) else {
            return .attraction
        }
        return TripPlaceCategory(rawValue: lower) ?? .attraction
    }

    private static func mapExpenseCategory(_ raw: String?) -> ExpenseCategory {
        guard let lower = raw?.lowercased().trimmingCharacters(in: .whitespacesAndNewlines) else {
            return .other
        }
        return ExpenseCategory(rawValue: lower) ?? .other
    }

    private static func mapSpotMode(_ raw: String?) -> PhotoSpotMode {
        guard let lower = raw?.lowercased().trimmingCharacters(in: .whitespacesAndNewlines) else {
            return .landscape
        }
        return PhotoSpotMode(rawValue: lower) ?? .landscape
    }

    private static func parseISODate(_ text: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.date(from: text.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private static func formatISODate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }
}
