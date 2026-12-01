import Testing
import UIKit
import ImageIO
@testable import DigitalExit

@MainActor struct P22TempTests {
    @Test func consentConditions() {
        for age in ["under13", "13_17", "18_plus"] {
            for guardian in [false, true] {
                for agreed in [false, true] {
                    #expect(TempOnboarding.canConsent(age: age, guardian: guardian, agreed: agreed) ==
                            (agreed && (age == "18_plus" || (age == "13_17" && guardian))))
                }
            }
        }
    }
    @Test func photoCropSizeJPEGAndGPSRemoval() throws {
        let side = DeviceRules.imageMaxSide
        let size = CGSize(width: side * 2, height: side)
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        let source = UIGraphicsImageRenderer(size: size, format: format).image { c in
            UIColor.red.setFill(); c.fill(CGRect(origin: .zero, size: size))
            UIColor.green.setFill(); c.fill(CGRect(x: side / 2, y: 0, width: side, height: side))
        }
        let original = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(original, "public.jpeg" as CFString, 1, nil))
        CGImageDestinationAddImage(destination, try #require(source.cgImage),
            [kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 35, kCGImagePropertyGPSLongitude: 139]] as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
        let jpeg = try TempPhoto.jpeg(original as Data)
        #expect(jpeg.count > 0 && jpeg.count <= DeviceRules.imageMaxBytes)
        let decoded = try #require(CGImageSourceCreateWithData(jpeg as CFData, nil))
        #expect(CGImageSourceGetType(decoded) == "public.jpeg" as CFString)
        let properties = try #require(CGImageSourceCopyPropertiesAtIndex(decoded, 0, nil) as? [CFString: Any])
        #expect(properties[kCGImagePropertyPixelWidth] as? Int == side)
        #expect(properties[kCGImagePropertyPixelHeight] as? Int == side)
        #expect(properties[kCGImagePropertyGPSDictionary] == nil)
        // 中央の緑だけが切り出される。端の赤を含まない。
        let image = try #require(CGImageSourceCreateImageAtIndex(decoded, 0, nil))
        var pixel = [UInt8](repeating: 0, count: 4)
        let context = try #require(CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        #expect(pixel[1] > pixel[0])
    }
    @Test func invalidPhotoRejected() {
        #expect(throws: APIError("invalid_input")) { try TempPhoto.jpeg(Data()) }
    }
}
