import UIKit

/// The core's premultiplied RGBA pictures (previews, pickers, thumbnails) as `UIImage`s.
enum PcImage {
    static func rgba(_ data: Data, width: UInt32, height: UInt32) -> UIImage? {
        let w = Int(width), h = Int(height)
        guard w > 0, h > 0, data.count >= w * h * 4,
              let provider = CGDataProvider(data: data as CFData),
              let image = CGImage(
                  width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                  space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                  provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent
              ) else { return nil }
        return UIImage(cgImage: image)
    }
}
