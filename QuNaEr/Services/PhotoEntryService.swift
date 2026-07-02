import SwiftData
import UIKit

enum PhotoEntrySaveError: Error {
    case imageSaveFailed
    case modelSaveFailed
    case cleanupFailed

    var userMessage: String {
        switch self {
        case .imageSaveFailed:
            "照片已选择，但保存到本地失败。"
        case .modelSaveFailed:
            "照片没有保存成功，请稍后重试。"
        case .cleanupFailed:
            "照片没有保存成功，临时图片也未能清理。请稍后重试。"
        }
    }
}

enum PhotoEntryService {
    @discardableResult
    static func addPhoto(
        _ image: UIImage,
        to trip: Trip,
        in modelContext: ModelContext,
        title: String = "旅行照片",
        capturedAt: Date = .now
    ) throws -> PhotoEntry {
        let fileName: String

        do {
            fileName = try ImageStorageService.saveImage(image)
        } catch {
            throw PhotoEntrySaveError.imageSaveFailed
        }

        let photo = PhotoEntry(
            title: title,
            imageFileName: fileName,
            capturedAt: capturedAt,
            createdAt: capturedAt,
            updatedAt: capturedAt
        )

        modelContext.insert(photo)
        trip.photos.append(photo)
        trip.updatedAt = capturedAt

        do {
            try modelContext.save()
            return photo
        } catch {
            trip.photos.removeAll { $0.id == photo.id }
            modelContext.delete(photo)

            do {
                try ImageStorageService.deleteImage(fileName: fileName)
            } catch {
                throw PhotoEntrySaveError.cleanupFailed
            }

            throw PhotoEntrySaveError.modelSaveFailed
        }
    }
}
