// Synthetic, in-memory two-column tables. No camera or file input.
import CoreGraphics
import CoreText
import ImageIO
import Foundation

@main enum Table {
    static func main() throws {
        for (lang, labels) in [("ja-JP", ["担当者", "請求担当者"]), ("en-US", ["Contact", "Billing contact"])] {
            for size in [26, 12, 8] {
                let w = size * 22, h = size * 5
                guard let canvas = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                             space: CGColorSpaceCreateDeviceRGB(),
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
                    throw CocoaError(.coderInvalidValue)
                }
                canvas.setFillColor(gray: 1, alpha: 1)
                canvas.fill(CGRect(x: 0, y: 0, width: w, height: h))
                canvas.setFillColor(gray: 0, alpha: 1)
                canvas.fill(CGRect(x: w/2, y: 0, width: 1, height: h))
                canvas.fill(CGRect(x: 0, y: h/2, width: w, height: 1))
                let font = CTFontCreateWithName((lang == "ja-JP" ? "HiraginoSans-W4" : "Helvetica") as CFString,
                                                CGFloat(size), nil)
                for i in 0..<4 {
                    canvas.textPosition = CGPoint(x: size + (i%2)*w/2, y: i<2 ? h/2+size : size)
                    let cell = NSAttributedString(string: [labels[0], "ID-1O1", labels[1], "ID-101"][i],
                        attributes: [NSAttributedString.Key(kCTFontAttributeName as String):font])
                    CTLineDraw(CTLineCreateWithAttributedString(cell), canvas)
                }
                guard let image = canvas.makeImage() else { throw CocoaError(.coderInvalidValue) }
                let png = NSMutableData()
                guard let encoder = CGImageDestinationCreateWithData(png, "public.png" as CFString, 1, nil) else {
                    throw CocoaError(.coderInvalidValue)
                }
                CGImageDestinationAddImage(encoder, image, nil)
                guard CGImageDestinationFinalize(encoder) else { throw CocoaError(.coderInvalidValue) }
                print(lang, size, png.base64EncodedString())
            }
        }
    }
}
