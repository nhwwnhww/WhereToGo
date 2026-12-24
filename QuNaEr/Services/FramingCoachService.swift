import CoreGraphics
import CoreLocation
import Foundation
import ImageIO
import UIKit
import Vision

enum FramingTipSeverity: String, Sendable {
    case good
    case adjust
    case warning
}

struct FramingTip: Identifiable, Sendable {
    let id = UUID()
    let category: String
    let title: String
    let detail: String
    let severity: FramingTipSeverity
    let systemImage: String
}

/// 归一化到 SwiftUI 坐标系（原点左上角，0...1）的视觉叠加层数据
struct FramingOverlayData: Sendable {
    let horizonTiltDegrees: Double?
    let salientRect: CGRect?
    let faceRects: [CGRect]
}

struct FramingAnalysisResult: Sendable {
    let mode: PhotoSpotMode
    let overallScore: Int
    let scoreLabel: String
    let headline: String
    let recommendedFocalLength: String
    let recommendedExposure: String
    let recommendedLightHint: String
    let averageBrightness: Double
    let highlightClipRatio: Double
    let shadowCrushRatio: Double
    let tips: [FramingTip]
    let overlay: FramingOverlayData
}

/// 纯本机离线取景小助手：基于 Apple Vision（地平线、显著性主体、人脸）+ 亮度直方图 + 太阳轨迹/天气联动分析。
enum FramingCoachService {
    static func analyze(
        image: UIImage,
        mode: PhotoSpotMode,
        solar: SolarSnapshot?,
        weather: LiveWeatherSnapshot?,
        exif: PhotoEXIFMetadata?
    ) async -> FramingAnalysisResult {
        // 预先在调用前拿到 CGImage 与方向，避免把 UIImage 跨线程传递
        let normalized = normalizedImageForAnalysis(image, maxDimension: 1200)
        guard let cgImage = normalized.cgImage else {
            return fallbackResult(mode: mode, solar: solar, weather: weather)
        }

        let solarPhase = solar?.phase
        let solarDirection = solar?.compassDirection
        let solarElevation = solar?.elevationDegrees
        let weatherHint = weather?.photographyWeatherHint
        let weatherSummary = weather.map { "\(Int($0.temperatureC.rounded()))°C \($0.conditionTitle)" }
        let exifFocal = exif?.focalLengthMM
        let exifAperture = exif?.aperture

        return await Task.detached(priority: .userInitiated) {
            let horizonDeg = detectHorizonTiltDegrees(cgImage: cgImage)
            let salientRect = detectSalientRect(cgImage: cgImage)
            let faceRects = detectFaces(cgImage: cgImage)
            let luma = analyzeLuminance(cgImage: cgImage)

            return buildResult(
                mode: mode,
                horizonDeg: horizonDeg,
                salientRect: salientRect,
                faceRects: faceRects,
                luma: luma,
                solarPhase: solarPhase,
                solarDirection: solarDirection,
                solarElevation: solarElevation,
                weatherSummary: weatherSummary,
                weatherHint: weatherHint,
                exifFocal: exifFocal,
                exifAperture: exifAperture
            )
        }.value
    }

    // MARK: - 图像归一化（消除 EXIF Orientation 旋转错位）

    private static func normalizedImageForAnalysis(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        let size = image.size
        guard size.width > 0, size.height > 0 else { return image }

        let scaleRatio = min(1.0, maxDimension / max(size.width, size.height))
        let targetSize = CGSize(
            width: max(1, (size.width * scaleRatio).rounded()),
            height: max(1, (size.height * scaleRatio).rounded())
        )

        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1.0
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: targetSize, format: format)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }
    }

    // MARK: - Apple Vision 检测

    private static func detectHorizonTiltDegrees(cgImage: CGImage) -> Double? {
        let request = VNDetectHorizonRequest()
        let handler = VNImageRequestHandler(cgImage: cgImage, orientation: .up, options: [:])
        do {
            try handler.perform([request])
            guard let obs = request.results?.first, obs.confidence >= 0.35 else {
                return nil
            }
            var deg = Double(obs.angle) * 180.0 / .pi
            // 归一化到 [-45, 45] 度范围
            while deg > 45 { deg -= 90 }
            while deg < -45 { deg += 90 }
            return deg
        } catch {
            return nil
        }
    }

    private static func detectSalientRect(cgImage: CGImage) -> CGRect? {
        let request = VNGenerateAttentionBasedSaliencyImageRequest()
        let handler = VNImageRequestHandler(cgImage: cgImage, orientation: .up, options: [:])
        do {
            try handler.perform([request])
            guard let obs = request.results?.first,
                  let objects = obs.salientObjects,
                  !objects.isEmpty else {
                return nil
            }
            // 取面积最大的显著区域，并从 Vision 左下原点转成 SwiftUI 左上原点
            let primary = objects.max(by: { ($0.boundingBox.width * $0.boundingBox.height) < ($1.boundingBox.width * $1.boundingBox.height) })!
            return visionToTopLeft(primary.boundingBox)
        } catch {
            return nil
        }
    }

    private static func detectFaces(cgImage: CGImage) -> [CGRect] {
        let request = VNDetectFaceRectanglesRequest()
        let handler = VNImageRequestHandler(cgImage: cgImage, orientation: .up, options: [:])
        do {
            try handler.perform([request])
            let results = request.results ?? []
            return results.map { visionToTopLeft($0.boundingBox) }
        } catch {
            return []
        }
    }

    private static func visionToTopLeft(_ rect: CGRect) -> CGRect {
        CGRect(
            x: rect.origin.x,
            y: max(0, 1.0 - rect.origin.y - rect.size.height),
            width: rect.size.width,
            height: rect.size.height
        )
    }

    // MARK: - 曝光与动态范围直方图分析

    private struct LuminanceStats: Sendable {
        let mean: Double
        let highlightClipRatio: Double
        let shadowCrushRatio: Double
        let contrastSpread: Double
    }

    private static func analyzeLuminance(cgImage: CGImage) -> LuminanceStats {
        let sampleW = 64
        let sampleH = 64
        var pixels = [UInt8](repeating: 0, count: sampleW * sampleH * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()

        guard let ctx = CGContext(
            data: &pixels,
            width: sampleW,
            height: sampleH,
            bitsPerComponent: 8,
            bytesPerRow: sampleW * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return LuminanceStats(mean: 0.5, highlightClipRatio: 0, shadowCrushRatio: 0, contrastSpread: 0.4)
        }

        ctx.interpolationQuality = .low
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: sampleW, height: sampleH))

        let total = sampleW * sampleH
        var sum: Double = 0
        var sumSq: Double = 0
        var hiCount = 0
        var loCount = 0

        for i in 0..<total {
            let offset = i * 4
            let r = Double(pixels[offset]) / 255.0
            let g = Double(pixels[offset + 1]) / 255.0
            let b = Double(pixels[offset + 2]) / 255.0
            let y = 0.2126 * r + 0.7152 * g + 0.0722 * b
            sum += y
            sumSq += y * y
            if y >= 0.95 { hiCount += 1 }
            if y <= 0.06 { loCount += 1 }
        }

        let mean = sum / Double(total)
        let variance = max(0, (sumSq / Double(total)) - (mean * mean))
        return LuminanceStats(
            mean: mean,
            highlightClipRatio: Double(hiCount) / Double(total),
            shadowCrushRatio: Double(loCount) / Double(total),
            contrastSpread: sqrt(variance)
        )
    }

    // MARK: - 综合摄影决策引擎

    private static func buildResult(
        mode: PhotoSpotMode,
        horizonDeg: Double?,
        salientRect: CGRect?,
        faceRects: [CGRect],
        luma: LuminanceStats,
        solarPhase: LightPhase?,
        solarDirection: String?,
        solarElevation: Double?,
        weatherSummary: String?,
        weatherHint: String?,
        exifFocal: Double?,
        exifAperture: Double?
    ) -> FramingAnalysisResult {
        var score = 84
        var tips: [FramingTip] = []

        // 1. 地平线检查
        if let deg = horizonDeg {
            let absDeg = abs(deg)
            if absDeg >= 2.2 {
                score -= 10
                let dir = deg > 0 ? "向右" : "向左"
                tips.append(FramingTip(
                    category: "水平线",
                    title: String(format: "地平线%@倾斜 %.1f°", dir, absDeg),
                    detail: "建议打开机身电子水平仪重新对齐；若拍海岸或建筑，微倾会明显削弱画面稳定感。",
                    severity: .warning,
                    systemImage: "level.fill"
                ))
            } else if absDeg >= 1.2 {
                score -= 4
                tips.append(FramingTip(
                    category: "水平线",
                    title: String(format: "轻微倾斜 %.1f°", absDeg),
                    detail: "现场略微调平即可，后期微裁 2% 也能轻松校正。",
                    severity: .adjust,
                    systemImage: "level"
                ))
            } else {
                score += 4
                tips.append(FramingTip(
                    category: "水平线",
                    title: "地平线非常平直",
                    detail: String(format: "偏差仅 %.1f°，画面重心稳定。", absDeg),
                    severity: .good,
                    systemImage: "checkmark.circle.fill"
                ))
            }
        }

        // 2. 模式专项构图与站位建议
        var recommendedFocal = mode == .portrait ? "50mm / 85mm" : "24mm 广角"
        var recommendedExposure = mode == .portrait ? "f/1.8–f/2.8 · 1/250s+" : "f/8–f/11 · ISO 100"

        if mode == .portrait {
            if let mainFace = faceRects.max(by: { ($0.width * $0.height) < ($1.width * $1.height) }) {
                let faceArea = mainFace.width * mainFace.height
                let topMargin = mainFace.minY
                let eyeLineY = mainFace.minY + mainFace.height * 0.4

                if topMargin < 0.06 {
                    score -= 8
                    tips.append(FramingTip(
                        category: "人像留白",
                        title: "头顶留白偏紧",
                        detail: "人物头顶贴近画面上沿容易压抑，建议后退半步或微微仰起镜头留出 10%–18% 呼吸空间。",
                        severity: .warning,
                        systemImage: "arrow.up.and.down.text.horizontal"
                    ))
                } else if topMargin > 0.36 {
                    score -= 6
                    tips.append(FramingTip(
                        category: "人像留白",
                        title: "上方空景偏多",
                        detail: "头顶留白超过 1/3，除非刻意强调建筑/天空环境，否则建议稍微下压镜头让眼神落在上三分线附近。",
                        severity: .adjust,
                        systemImage: "arrow.down.to.line"
                    ))
                } else if (0.24...0.42).contains(eyeLineY) {
                    score += 6
                    tips.append(FramingTip(
                        category: "人像构图",
                        title: "眼神位置贴合上三分线",
                        detail: "头部留白与视线落点比例舒适，视觉焦点自然。",
                        severity: .good,
                        systemImage: "person.crop.rectangle.fill"
                    ))
                }

                if faceArea >= 0.09 {
                    recommendedFocal = "85mm 中长焦特写"
                    recommendedExposure = "f/1.8–f/2.2 · 对焦眼部"
                    tips.append(FramingTip(
                        category: "焦段与站位",
                        title: "特写/半身比例，推荐 85mm",
                        detail: "人物占比较大，站远 1–2 米用中长焦压缩背景可避免面部广角畸变，同时虚化杂乱背景。",
                        severity: .good,
                        systemImage: "camera.metering.spot"
                    ))
                } else if faceArea >= 0.025 {
                    recommendedFocal = "50mm 经典人文人像"
                    recommendedExposure = "f/2.0–f/2.8 · 1/250s"
                    tips.append(FramingTip(
                        category: "焦段与站位",
                        title: "半身/七分身机位，推荐 50mm",
                        detail: "兼顾人物神态与背景交代；可让人物侧身 30° 并寻找斜侧光勾勒轮廓。",
                        severity: .good,
                        systemImage: "viewfinder"
                    ))
                } else {
                    recommendedFocal = "35mm 环境人像"
                    recommendedExposure = "f/2.8–f/4 · 保留背景层次"
                    tips.append(FramingTip(
                        category: "焦段与站位",
                        title: "环境人像比例，推荐 35mm",
                        detail: "人物在画面中较小，建议利用道路、栏杆或建筑门框作为引导线把视线带向人物。",
                        severity: .adjust,
                        systemImage: "figure.stand"
                    ))
                }
            } else {
                score -= 5
                recommendedFocal = "35mm / 50mm 踩点试拍"
                tips.append(FramingTip(
                    category: "空镜踩点",
                    title: "画面中未检测到人脸（踩点参考图）",
                    detail: "建议让拍摄对象站在三分线交点附近，避开杂乱树枝或电线穿过头顶的位置。",
                    severity: .adjust,
                    systemImage: "person.badge.plus"
                ))
            }
        } else {
            // 风光模式构图分析
            if let rect = salientRect {
                let cx = rect.midX
                let cy = rect.midY
                let area = rect.width * rect.height
                let thirdPoints: [(Double, Double)] = [
                    (1.0 / 3.0, 1.0 / 3.0),
                    (2.0 / 3.0, 1.0 / 3.0),
                    (1.0 / 3.0, 2.0 / 3.0),
                    (2.0 / 3.0, 2.0 / 3.0)
                ]
                let minDist = thirdPoints
                    .map { hypot(cx - $0.0, cy - $0.1) }
                    .min() ?? 0.5

                if minDist <= 0.14 {
                    score += 6
                    tips.append(FramingTip(
                        category: "三分构图",
                        title: "主体紧贴三分兴趣点",
                        detail: "视觉重心分布均衡，风光层次感自然。",
                        severity: .good,
                        systemImage: "grid"
                    ))
                } else if hypot(cx - 0.5, cy - 0.5) <= 0.12 {
                    tips.append(FramingTip(
                        category: "构图变化",
                        title: "当前为中心对称构图",
                        detail: "适合倒影、道路延伸或对称建筑；如果场景不对称，可尝试把主体偏移到左右 1/3 线增强张力。",
                        severity: .adjust,
                        systemImage: "square.split.2x2"
                    ))
                } else {
                    score -= 4
                    let horizAdvice = cx < 0.3 ? "向右平移镜头" : (cx > 0.7 ? "向左平移镜头" : "微调机位")
                    tips.append(FramingTip(
                        category: "三分构图",
                        title: "主体略偏边缘，建议\(horizAdvice)",
                        detail: "让主要景物落入九宫格交点附近，并在前景加入礁石、栏杆或道路引导线增强纵深。",
                        severity: .adjust,
                        systemImage: "arrow.left.and.right.square"
                    ))
                }

                if area < 0.10 {
                    recommendedFocal = "70–200mm 长焦裁切"
                    recommendedExposure = "f/8 · 开启防抖或三脚架"
                    tips.append(FramingTip(
                        category: "焦段建议",
                        title: "远景主体偏小，可切长焦压缩空间",
                        detail: "如果前景较空洞，改用长焦抓取局部山脊、海浪或建筑群的几何层次会更出片。",
                        severity: .adjust,
                        systemImage: "plus.magnifyingglass"
                    ))
                } else if area > 0.55 {
                    recommendedFocal = "16–24mm 超广角"
                    recommendedExposure = "f/8–f/11 · 低机位前景"
                    tips.append(FramingTip(
                        category: "焦段建议",
                        title: "大场景满幅，推荐广角低机位",
                        detail: "稍微蹲低贴近地面前景，用广角拉大近大远小的视觉冲击力。",
                        severity: .good,
                        systemImage: "mountain.2.fill"
                    ))
                }
            }
        }

        // 3. 曝光与反差诊断
        if luma.highlightClipRatio > 0.14 {
            score -= 8
            tips.append(FramingTip(
                category: "曝光控制",
                title: "高光区域存在过曝风险（\(Int(luma.highlightClipRatio * 100))%）",
                detail: "建议点击天空最亮处测光并下压 -0.7 到 -1.0 EV，保住云层和天空细节，暗部留给后期拉回。",
                severity: .warning,
                systemImage: "sun.max.trianglebadge.exclamationmark"
            ))
        } else if luma.shadowCrushRatio > 0.25 && luma.mean < 0.28 {
            score -= 5
            tips.append(FramingTip(
                category: "曝光控制",
                title: "画面整体偏暗，暗部细节易丢失",
                detail: "可适当 +0.7 EV 或放慢快门；若是夜景/蓝调风光，建议上三脚架低 ISO 长曝光。",
                severity: .adjust,
                systemImage: "moon.fill"
            ))
        } else if luma.highlightClipRatio > 0.08 && luma.shadowCrushRatio > 0.16 {
            tips.append(FramingTip(
                category: "大光比提示",
                title: "明暗反差极大，建议开启 HDR / 包围曝光",
                detail: "天空与暗部差距明显，拍 3 张包围曝光（-1/0/+1 EV）或开启 RAW 格式保留最大宽容度。",
                severity: .adjust,
                systemImage: "circle.lefthalf.filled"
            ))
        } else {
            score += 4
            tips.append(FramingTip(
                category: "曝光控制",
                title: "明暗影调均衡，动态范围健康",
                detail: "高光未明显死白、暗部过渡自然，非常适合直接出片或轻度调色。",
                severity: .good,
                systemImage: "sun.min.fill"
            ))
        }

        // 4. 实时太阳轨迹与天气联动提示
        var lightHint = "黄金时刻侧逆光立体感最佳"
        if let phase = solarPhase {
            let dirText = solarDirection.map { "太阳位于\($0)" } ?? "注意太阳方向"
            let elevText = solarElevation.map { String(format: "高度 %.0f°", $0) } ?? ""
            switch phase {
            case .morningGoldenHour, .eveningGoldenHour:
                lightHint = "\(phase.rawValue) · \(dirText)"
                tips.append(FramingTip(
                    category: "黄金用光",
                    title: "正值\(phase.rawValue)（\(dirText)）",
                    detail: mode == .portrait
                        ? "让太阳在人物侧后方 45° 打出温暖发丝光，面部补一点自然反射光即可出片。"
                        : "侧光最能勾勒地形和建筑纹理；正逆光拍剪影可适当减曝光。",
                    severity: .good,
                    systemImage: "sun.horizon.fill"
                ))
            case .morningBlueHour, .eveningBlueHour:
                lightHint = "\(phase.rawValue) · 冷暖撞色"
                recommendedExposure = mode == .portrait ? "f/1.8 · 借环境灯补光" : "三脚架 · 1s–4s 慢门"
                tips.append(FramingTip(
                    category: "蓝调用光",
                    title: "当前为\(phase.rawValue)黄金窗口",
                    detail: "天空呈深蓝色与城市暖灯冷暖对比极强，风光建议上三脚架拍丝绸水面或车轨。",
                    severity: .good,
                    systemImage: "twilight"
                ))
            case .daylight:
                lightHint = "日间强光 · \(dirText) \(elevText)"
                tips.append(FramingTip(
                    category: "现场光线",
                    title: "当前为日间光（\(dirText)）",
                    detail: mode == .portrait
                        ? "顶光容易在眼窝产生阴影，优先把人物安排在建筑阴影、树荫或走廊散射光下。"
                        : "中午光线偏平，建议用建筑线条、水面反光或长焦局部规避大面积死白天空。",
                    severity: .adjust,
                    systemImage: "sun.max.fill"
                ))
            case .night:
                lightHint = "夜间夜景 · 建议三脚架或大光圈"
                recommendedExposure = mode == .portrait ? "f/1.4–f/2.0 · 借橱窗/街灯光" : "f/8 · 4s–15s · ISO 100"
                tips.append(FramingTip(
                    category: "夜景用光",
                    title: "夜间弱光环境",
                    detail: mode == .portrait
                        ? "贴近霓虹、橱窗或路灯侧光面站位，避免完全背光导致肤色噪点。"
                        : "开启 2 秒定时或快门线防止机震，高光建筑灯光处轻微欠曝更通透。",
                    severity: .adjust,
                    systemImage: "moon.stars.fill"
                ))
            }
        }

        if let weatherSummary, let weatherHint {
            tips.append(FramingTip(
                category: "实时天气",
                title: "现场天气：\(weatherSummary)",
                detail: weatherHint,
                severity: .good,
                systemImage: "cloud.sun.fill"
            ))
        }

        // 若照片自带 EXIF 焦段，补充对照参考
        if let exifFocal {
            let apText = exifAperture.map { String(format: " f/%.1f", $0) } ?? ""
            recommendedFocal = "\(Int(exifFocal.rounded()))mm\(apText)（原图 EXIF）"
        }

        let clampedScore = max(52, min(98, score))
        let scoreLabel: String
        let headline: String
        if clampedScore >= 86 {
            scoreLabel = "构图扎实"
            headline = mode == .portrait
                ? "人像比例与影调状态不错，可直接按提示微调光线出片"
                : "画面重心稳定、影调健康，适合收录为精选机位"
        } else if clampedScore >= 74 {
            scoreLabel = "微调更出片"
            headline = "底子不错，按下方 1–2 条站位或曝光提示微调后提升会很明显"
        } else {
            scoreLabel = "建议换机位"
            headline = "当前角度存在明显倾斜或大光比问题，建议微调站位重取景"
        }

        return FramingAnalysisResult(
            mode: mode,
            overallScore: clampedScore,
            scoreLabel: scoreLabel,
            headline: headline,
            recommendedFocalLength: recommendedFocal,
            recommendedExposure: recommendedExposure,
            recommendedLightHint: lightHint,
            averageBrightness: luma.mean,
            highlightClipRatio: luma.highlightClipRatio,
            shadowCrushRatio: luma.shadowCrushRatio,
            tips: tips,
            overlay: FramingOverlayData(
                horizonTiltDegrees: horizonDeg,
                salientRect: salientRect,
                faceRects: faceRects
            )
        )
    }

    private static func fallbackResult(
        mode: PhotoSpotMode,
        solar: SolarSnapshot?,
        weather: LiveWeatherSnapshot?
    ) -> FramingAnalysisResult {
        FramingAnalysisResult(
            mode: mode,
            overallScore: 75,
            scoreLabel: "基础参考",
            headline: "未能解析图片像素，已根据当前模式生成通用取景建议",
            recommendedFocalLength: mode == .portrait ? "50mm / 85mm" : "24mm 广角",
            recommendedExposure: mode == .portrait ? "f/2.0 · 1/250s" : "f/8 · ISO 100",
            recommendedLightHint: solar?.phase.rawValue ?? "黄金时刻侧逆光",
            averageBrightness: 0.5,
            highlightClipRatio: 0,
            shadowCrushRatio: 0,
            tips: [
                FramingTip(
                    category: "通用构图",
                    title: mode == .portrait ? "眼神贴近上三分线" : "前景 + 中景 + 远景三层纵深",
                    detail: weather?.photographyWeatherHint ?? "先打开九宫格与水平仪，把视觉焦点放到交点附近。",
                    severity: .adjust,
                    systemImage: "viewfinder"
                )
            ],
            overlay: FramingOverlayData(horizonTiltDegrees: nil, salientRect: nil, faceRects: [])
        )
    }
}
