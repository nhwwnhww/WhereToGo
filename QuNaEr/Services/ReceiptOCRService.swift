import Foundation
import UIKit
@preconcurrency import Vision

struct ReceiptOCRResult {
    let rawText: String
    let merchantName: String?
    let amountMinorUnits: Int?
    let currencyCode: String?
    let date: Date?
    let confidence: Double
}

/// 基于 Apple Vision 的本地离线小票 OCR 识别服务（免网络、免 API Key）。
enum ReceiptOCRService {
    static func recognize(image: UIImage, defaultCurrencyCode: String) async throws -> ReceiptOCRResult {
        guard let cgImage = image.cgImage else {
            return ReceiptOCRResult(
                rawText: "",
                merchantName: nil,
                amountMinorUnits: nil,
                currencyCode: nil,
                date: nil,
                confidence: 0
            )
        }

        return try await withCheckedThrowingContinuation { continuation in
            let request = VNRecognizeTextRequest { request, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }

                let observations = (request.results as? [VNRecognizedTextObservation]) ?? []
                var lines: [String] = []
                var confidenceSum: Double = 0

                for obs in observations {
                    if let candidate = obs.topCandidates(1).first {
                        let text = candidate.string.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !text.isEmpty {
                            lines.append(text)
                            confidenceSum += Double(candidate.confidence)
                        }
                    }
                }

                let avgConfidence = lines.isEmpty ? 0 : confidenceSum / Double(lines.count)
                let rawText = lines.joined(separator: "\n")
                let currency = detectCurrency(in: rawText) ?? defaultCurrencyCode
                let merchant = extractMerchant(from: lines)
                let amount = extractTotalMinorUnits(from: lines, currencyCode: currency)
                let parsedDate = extractDate(from: lines)

                continuation.resume(
                    returning: ReceiptOCRResult(
                        rawText: rawText,
                        merchantName: merchant,
                        amountMinorUnits: amount,
                        currencyCode: currency,
                        date: parsedDate,
                        confidence: avgConfidence
                    )
                )
            }

            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            request.recognitionLanguages = ["zh-Hans", "zh-Hant", "en-US"]

            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    try handler.perform([request])
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private static func detectCurrency(in text: String) -> String? {
        let upper = text.uppercased()
        if upper.contains("AUD") || upper.contains("A$") || upper.contains("GST") || upper.contains("ABN") {
            return "AUD"
        }
        if upper.contains("CNY") || upper.contains("RMB") || text.contains("￥") || text.contains("元") {
            return "CNY"
        }
        if upper.contains("JPY") || text.contains("円") {
            return "JPY"
        }
        if upper.contains("USD") || upper.contains("US$") {
            return "USD"
        }
        if upper.contains("EUR") || text.contains("€") {
            return "EUR"
        }
        if upper.contains("GBP") || text.contains("£") {
            return "GBP"
        }
        return nil
    }

    private static func extractMerchant(from lines: [String]) -> String? {
        let skipKeywords = ["tax invoice", "receipt", "abn", "gst", "eftpos", "visa", "mastercard", "date", "time", "tel", "phone", "欢迎光临", "结账单", "收据"]
        for line in lines.prefix(6) {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed.count >= 2, trimmed.count <= 42 else { continue }
            let lower = trimmed.lowercased()
            if skipKeywords.contains(where: { lower.contains($0) }) { continue }
            let digitCount = trimmed.filter(\.isNumber).count
            if Double(digitCount) / Double(trimmed.count) > 0.45 { continue }
            return trimmed
        }
        return nil
    }

    private static func extractTotalMinorUnits(from lines: [String], currencyCode: String) -> Int? {
        let totalKeywords = ["grand total", "total due", "amount due", "total", "balance due", "eftpos", "合计", "总计", "应付", "实付", "小计"]
        let ignoreKeywords = ["change", "cash tendered", "gst", "tax", "discount", "找零", "优惠", "税"]

        var prioritizedCandidates: [Decimal] = []
        var fallbackCandidates: [Decimal] = []

        for (idx, line) in lines.enumerated() {
            let lower = line.lowercased()
            let numbers = extractAmounts(from: line)
            if !numbers.isEmpty {
                fallbackCandidates.append(contentsOf: numbers)
            }

            let isTotalLine = totalKeywords.contains { lower.contains($0) }
            let isIgnored = ignoreKeywords.contains { lower.contains($0) }
            if isTotalLine && !isIgnored {
                if let lastNum = numbers.last {
                    prioritizedCandidates.append(lastNum)
                } else if idx + 1 < lines.count {
                    // 金额有时在 TOTAL 下一行
                    if let nextNum = extractAmounts(from: lines[idx + 1]).last {
                        prioritizedCandidates.append(nextNum)
                    }
                }
            }
        }

        let bestAmount = prioritizedCandidates.max() ?? fallbackCandidates.max()
        guard let bestAmount, bestAmount > 0 else { return nil }
        return MoneyUtilities.minorUnits(from: bestAmount, currencyCode: currencyCode)
    }

    private static func extractAmounts(from text: String) -> [Decimal] {
        let pattern = #"(?:[$¥￥€£]|AUD|USD|CNY|JPY)?\s*([0-9]{1,6}(?:,[0-9]{3})*(?:\.[0-9]{1,2}))"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return []
        }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        let matches = regex.matches(in: text, range: range)
        return matches.compactMap { match -> Decimal? in
            guard match.numberOfRanges >= 2, let r = Range(match.range(at: 1), in: text) else {
                return nil
            }
            let raw = text[r].replacingOccurrences(of: ",", with: "")
            return Decimal(string: raw, locale: Locale(identifier: "en_US_POSIX"))
        }
    }

    private static func extractDate(from lines: [String]) -> Date? {
        let formats = [
            "dd/MM/yyyy", "dd-MM-yyyy", "yyyy-MM-dd", "yyyy/MM/dd",
            "dd/MM/yy", "dd MMM yyyy", "MMM dd, yyyy"
        ]
        let regexPatterns = [
            #"\b\d{4}[-/]\d{1,2}[-/]\d{1,2}\b"#,
            #"\b\d{1,2}[-/]\d{1,2}[-/]\d{2,4}\b"#,
            #"\b\d{1,2}\s+[A-Za-z]{3}\s+\d{4}\b"#
        ]

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")

        for line in lines {
            for pattern in regexPatterns {
                guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
                let range = NSRange(line.startIndex..<line.endIndex, in: line)
                if let match = regex.firstMatch(in: line, range: range),
                   let r = Range(match.range, in: line) {
                    let candidate = String(line[r])
                    for fmt in formats {
                        formatter.dateFormat = fmt
                        if let date = formatter.date(from: candidate) {
                            return date
                        }
                    }
                }
            }
        }
        return nil
    }
}
