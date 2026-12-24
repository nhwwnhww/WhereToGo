import Foundation

struct ParsedExpenseCommand: Equatable {
    let title: String
    let amountDecimal: Decimal
    let currencyCode: String
    let category: ExpenseCategory
    let splitMode: ExpenseSplitMode?
    let participantCount: Int?
    let paidBySelf: Bool
}

enum AssistantCommandIntent: Equatable {
    case createExpense(ParsedExpenseCommand)
    case switchExplore(mode: ExploreMode, subFilterName: String?)
    case openRadar
    case unknown(String)
}

/// 自然语言/语音速记解析器（本地零延迟、完全离线可用）。
enum NaturalLanguageCommandService {
    static func parse(
        input: String,
        defaultCurrency: String
    ) async -> AssistantCommandIntent {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return .unknown("请输入或说出指令，例如「打车 48 刀 4 个人平摊」。")
        }
        return parseLocally(trimmed, defaultCurrency: defaultCurrency)
    }

    static func parseLocally(_ text: String, defaultCurrency: String) -> AssistantCommandIntent {
        let lower = text.lowercased()

        // 场景雷达意图
        if lower.contains("雷达") || lower.contains("现在去哪") || lower.contains("推荐一下") || lower.contains("光线") || lower.contains("天气") {
            return .openRadar
        }

        // 探索/机位切换意图（无金额时优先判断）
        let extractedAmount = extractFirstNumber(in: text)
        let hasMoneyHint = lower.contains("块") || lower.contains("元") || lower.contains("刀") || lower.contains("aud") || lower.contains("usd") || lower.contains("cny") || lower.contains("花") || lower.contains("付") || lower.contains("平摊") || lower.contains("aa") || lower.contains("拼车") || lower.contains("油费") || lower.contains("打车") || lower.contains("买单") || lower.contains("消费")

        if !(extractedAmount != nil && hasMoneyHint) {
            if lower.contains("人像") || lower.contains("拍人") || lower.contains("街拍") || lower.contains("portrait") {
                return .switchExplore(mode: .portrait, subFilterName: nil)
            }
            if lower.contains("风光") || lower.contains("日落") || lower.contains("日出") || lower.contains("机位") || lower.contains("拍照") || lower.contains("landscape") {
                return .switchExplore(mode: .landscape, subFilterName: nil)
            }
            if lower.contains("咖啡") || lower.contains("cafe") || lower.contains("coffee") {
                return .switchExplore(mode: .nearby, subFilterName: "咖啡")
            }
            if lower.contains("吃") || lower.contains("餐厅") || lower.contains("美食") || lower.contains("夜宵") || lower.contains("饭") {
                return .switchExplore(mode: .nearby, subFilterName: "美食")
            }
            if lower.contains("景点") || lower.contains("去哪玩") || lower.contains("好玩") {
                return .switchExplore(mode: .nearby, subFilterName: "景点")
            }
        }

        // 消费/分账意图
        if let amount = extractedAmount, amount > 0 {
            let currency = detectCurrency(in: lower, fallback: defaultCurrency)
            let category = detectCategory(in: lower)
            let splitMode = detectSplitMode(in: lower)
            let peopleCount = extractPeopleCount(in: text)
            let title = inferTitle(from: text, category: category)

            return .createExpense(
                ParsedExpenseCommand(
                    title: title,
                    amountDecimal: amount,
                    currencyCode: currency,
                    category: category,
                    splitMode: splitMode ?? (peopleCount != nil ? .equal : nil),
                    participantCount: peopleCount,
                    paidBySelf: !lower.contains("他付") && !lower.contains("别人付")
                )
            )
        }

        return .unknown("没完全听懂「\(text)」。试试说「刚才加油 65 刀 4 个人拼车」或「附近适合拍人像的地方」。")
    }

    private static func extractFirstNumber(in text: String) -> Decimal? {
        let pattern = #"([0-9]+(?:\.[0-9]{1,2})?)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        let matches = regex.matches(in: text, range: range)
        for match in matches {
            guard let r = Range(match.range(at: 1), in: text) else { continue }
            let token = String(text[r])
            let afterIdx = r.upperBound
            let suffix = String(text[afterIdx...]).trimmingCharacters(in: .whitespaces)
            if suffix.hasPrefix("人") || suffix.hasPrefix("个人") || suffix.hasPrefix("位") {
                continue
            }
            if let val = Decimal(string: token, locale: Locale(identifier: "en_US_POSIX")), val > 0 {
                return val
            }
        }
        return nil
    }

    private static func extractPeopleCount(in text: String) -> Int? {
        let cnMap: [String: Int] = ["两": 2, "二": 2, "三": 3, "四": 4, "五": 5, "六": 6, "七": 7, "八": 8, "九": 9, "十": 10]
        for (cn, num) in cnMap {
            if text.contains("\(cn)个人") || text.contains("\(cn)人") || text.contains("\(cn)位") {
                return num
            }
        }
        let pattern = #"([2-9]|1[0-5])\s*(?:个?人|位|people)"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        if let match = regex.firstMatch(in: text, range: range),
           let r = Range(match.range(at: 1), in: text) {
            return Int(text[r])
        }
        return nil
    }

    private static func detectCurrency(in lower: String, fallback: String) -> String {
        if lower.contains("aud") || lower.contains("澳币") || lower.contains("澳元") { return "AUD" }
        if lower.contains("cny") || lower.contains("rmb") || lower.contains("人民币") || lower.contains("块") || lower.contains("元") { return "CNY" }
        if lower.contains("usd") || lower.contains("美金") || lower.contains("美元") { return "USD" }
        if lower.contains("jpy") || lower.contains("日元") { return "JPY" }
        if lower.contains("eur") || lower.contains("欧元") { return "EUR" }
        if lower.contains("gbp") || lower.contains("英镑") { return "GBP" }
        if lower.contains("刀") || lower.contains("$") {
            return fallback == "CNY" ? "AUD" : fallback
        }
        return fallback
    }

    private static func detectCategory(in lower: String) -> ExpenseCategory {
        if lower.contains("油") || lower.contains("加油") || lower.contains("fuel") || lower.contains("petrol") {
            return .fuel
        }
        if lower.contains("打车") || lower.contains("uber") || lower.contains("拼车") || lower.contains("地铁") || lower.contains("火车") || lower.contains("停车") || lower.contains("高速") || lower.contains("机票") {
            return .transport
        }
        if lower.contains("酒店") || lower.contains("住宿") || lower.contains("民宿") || lower.contains("airbnb") || lower.contains("房费") {
            return .accommodation
        }
        if lower.contains("门票") || lower.contains("公园") || lower.contains("展") || lower.contains("ticket") {
            return .ticket
        }
        if lower.contains("买") || lower.contains("购物") || lower.contains("超市") || lower.contains("纪念品") {
            return .shopping
        }
        if lower.contains("吃") || lower.contains("饭") || lower.contains("餐") || lower.contains("咖啡") || lower.contains("奶茶") || lower.contains("面") || lower.contains("火锅") || lower.contains("烧烤") || lower.contains("brunch") {
            return .food
        }
        return .other
    }

    private static func detectSplitMode(in lower: String) -> ExpenseSplitMode? {
        if lower.contains("拼车") || lower.contains("油费") {
            return .carpool
        }
        if lower.contains("平摊") || lower.contains("均摊") || lower.contains("aa") || lower.contains("分账") || lower.contains("分摊") {
            return .equal
        }
        return nil
    }

    private static func inferTitle(from text: String, category: ExpenseCategory) -> String {
        let keywords: [(String, String)] = [
            ("打车", "打车"), ("uber", "Uber 打车"), ("加油", "加油"), ("油费", "油费"),
            ("停车", "停车费"), ("早饭", "早餐"), ("午饭", "午餐"), ("晚饭", "晚餐"),
            ("夜宵", "夜宵"), ("咖啡", "咖啡"), ("拉面", "拉面"), ("火锅", "火锅"),
            ("酒店", "酒店住宿"), ("民宿", "民宿"), ("门票", "门票"), ("超市", "超市采购")
        ]
        let lower = text.lowercased()
        for (k, label) in keywords {
            if lower.contains(k) { return label }
        }
        return category.displayName
    }
}
