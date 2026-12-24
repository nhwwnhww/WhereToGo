import CoreLocation
import Foundation
import ImageIO

struct PhotoEXIFMetadata {
    var latitude: Double?
    var longitude: Double?
    var capturedAt: Date?
    var focalLengthMM: Double?
    var aperture: Double?
    var exposureTime: String?
    var iso: Int?

    var coordinate: CLLocationCoordinate2D? {
        guard
            let latitude,
            let longitude,
            (-90...90).contains(latitude),
            (-180...180).contains(longitude)
        else {
            return nil
        }
        return CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    var hasCameraSettings: Bool {
        focalLengthMM != nil || aperture != nil || exposureTime != nil || iso != nil
    }
}

enum PhotoEXIFService {
    static func extractMetadata(from imageData: Data) -> PhotoEXIFMetadata {
        var result = PhotoEXIFMetadata()

        guard
            let source = CGImageSourceCreateWithData(imageData as CFData, nil),
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        else {
            return result
        }

        // GPS
        if let gps = properties[kCGImagePropertyGPSDictionary] as? [CFString: Any] {
            if let lat = gps[kCGImagePropertyGPSLatitude] as? Double,
               let latRef = gps[kCGImagePropertyGPSLatitudeRef] as? String {
                result.latitude = latRef == "S" ? -abs(lat) : abs(lat)
            }
            if let lon = gps[kCGImagePropertyGPSLongitude] as? Double,
               let lonRef = gps[kCGImagePropertyGPSLongitudeRef] as? String {
                result.longitude = lonRef == "W" ? -abs(lon) : abs(lon)
            }
        }

        // EXIF
        if let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any] {
            if let focal35 = exif[kCGImagePropertyExifFocalLenIn35mmFilm] as? Double, focal35 > 0 {
                result.focalLengthMM = focal35
            } else if let focal = exif[kCGImagePropertyExifFocalLength] as? Double, focal > 0 {
                result.focalLengthMM = focal
            }

            if let fNumber = exif[kCGImagePropertyExifFNumber] as? Double, fNumber > 0 {
                result.aperture = fNumber
            }

            if let exp = exif[kCGImagePropertyExifExposureTime] as? Double, exp > 0 {
                if exp >= 1.0 {
                    result.exposureTime = String(format: "%.1fs", exp)
                } else {
                    let denom = max(1, Int((1.0 / exp).rounded()))
                    result.exposureTime = "1/\(denom)s"
                }
            }

            if let isoArray = exif[kCGImagePropertyExifISOSpeedRatings] as? [Int], let firstISO = isoArray.first {
                result.iso = firstISO
            }

            if let dateString = exif[kCGImagePropertyExifDateTimeOriginal] as? String {
                result.capturedAt = parseExifDate(dateString)
            }
        }

        return result
    }

    private static func parseExifDate(_ string: String) -> Date? {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        return formatter.date(from: string)
    }
}
