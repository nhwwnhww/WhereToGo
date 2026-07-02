import Foundation
import UIKit

enum ImageStorageService {
    private static let fileManager = FileManager.default
    private static let pathResolver = ImageStoragePathResolver()

    static func saveImage(_ image: UIImage, compressionQuality: CGFloat = 0.85) throws -> String {
        try ensureImagesDirectoryExists()

        let fileName = pathResolver.makeImageFileName()
        let url = imageURL(fileName: fileName)
        let clampedQuality = min(max(compressionQuality, 0), 1)

        guard let data = image.jpegData(compressionQuality: clampedQuality) else {
            throw ImageStorageError.jpegEncodingFailed
        }

        try data.write(to: url, options: [.atomic])
        return fileName
    }

    static func loadImage(fileName: String) -> UIImage? {
        let trimmedFileName = fileName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedFileName.isEmpty else {
            return nil
        }

        for url in candidateURLs(for: trimmedFileName) {
            if let image = UIImage(contentsOfFile: url.path) {
                return image
            }
        }

        return nil
    }

    static func deleteImage(fileName: String) throws {
        let trimmedFileName = fileName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedFileName.isEmpty else {
            return
        }

        let url = imageURL(fileName: trimmedFileName)

        guard fileManager.fileExists(atPath: url.path) else {
            return
        }

        try fileManager.removeItem(at: url)
    }

    static func deleteImages(fileNames: [String]) throws {
        let uniqueFileNames = Set(
            fileNames
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
        )

        for fileName in uniqueFileNames {
            try deleteImage(fileName: fileName)
        }
    }

    static func imageURL(fileName: String) -> URL {
        pathResolver.imageURL(fileName: fileName)
    }

    private static func ensureImagesDirectoryExists() throws {
        try fileManager.createDirectory(
            at: pathResolver.imagesDirectoryURL,
            withIntermediateDirectories: true
        )
    }

    private static func candidateURLs(for fileName: String) -> [URL] {
        pathResolver.candidateURLs(fileName: fileName)
    }
}

enum ImageStorageError: Error {
    case jpegEncodingFailed
}

struct ImageStoragePathResolver {
    private let fileManager: FileManager
    private let baseDirectoryURL: URL
    private let imagesDirectoryName: String

    init(
        fileManager: FileManager = .default,
        baseDirectoryURL: URL? = nil,
        imagesDirectoryName: String = "images"
    ) {
        self.fileManager = fileManager
        self.baseDirectoryURL = baseDirectoryURL ?? Self.defaultBaseDirectoryURL(fileManager: fileManager)
        self.imagesDirectoryName = imagesDirectoryName
    }

    var imagesDirectoryURL: URL {
        baseDirectoryURL.appendingPathComponent(imagesDirectoryName, isDirectory: true)
    }

    func makeImageFileName(id: UUID = UUID()) -> String {
        "\(id.uuidString).jpg"
    }

    func imageURL(fileName: String) -> URL {
        imagesDirectoryURL.appendingPathComponent(safeFileName(from: fileName))
    }

    func candidateURLs(fileName: String) -> [URL] {
        let safeFileName = safeFileName(from: fileName)
        var urls = [
            imageURL(fileName: safeFileName)
        ]

        if let documentsURL = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first {
            urls.append(documentsURL.appendingPathComponent(safeFileName))
            urls.append(
                documentsURL
                    .appendingPathComponent(imagesDirectoryName, isDirectory: true)
                    .appendingPathComponent(safeFileName)
            )
        }

        return urls
    }

    func safeFileName(from fileName: String) -> String {
        URL(fileURLWithPath: fileName.trimmingCharacters(in: .whitespacesAndNewlines)).lastPathComponent
    }

    private static func defaultBaseDirectoryURL(fileManager: FileManager) -> URL {
        if let applicationSupportURL = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            return applicationSupportURL
        }

        return fileManager.temporaryDirectory
    }
}
