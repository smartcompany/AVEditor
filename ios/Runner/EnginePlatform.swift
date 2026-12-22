import AVFoundation
import CoreGraphics
import ImageIO
#if os(iOS)
import Flutter
import UIKit
#else
import AppKit
import FlutterMacOS
import UniformTypeIdentifiers
#endif

// The few places the native video engine needs UIKit on iOS and AppKit /
// ImageIO on macOS. The engine files (NativeVideoEngine*.swift) are shared
// by both Runner targets; everything platform-specific lives here.

extension FlutterPluginRegistrar {
  #if os(iOS)
  var engineMessenger: FlutterBinaryMessenger { messenger() }
  var engineTextures: FlutterTextureRegistry { textures() }
  #else
  var engineMessenger: FlutterBinaryMessenger { messenger }
  var engineTextures: FlutterTextureRegistry { textures }
  #endif
}

/// Calls [tick] about 30 times a second on the main run loop.
final class EngineDisplayLink {
  #if os(iOS)
  private var link: CADisplayLink?
  #else
  private var timer: Timer?
  #endif
  private let tick: () -> Void

  init(tick: @escaping () -> Void) {
    self.tick = tick
    #if os(iOS)
    let link = CADisplayLink(target: self, selector: #selector(fire))
    if #available(iOS 15.0, *) {
      link.preferredFrameRateRange = CAFrameRateRange(minimum: 24, maximum: 30, preferred: 30)
    } else {
      link.preferredFramesPerSecond = 30
    }
    link.add(to: .main, forMode: .common)
    self.link = link
    #else
    // macOS 13 has no CADisplayLink; a 30 fps timer matches the iOS rate.
    let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
      self?.tick()
    }
    RunLoop.main.add(timer, forMode: .common)
    self.timer = timer
    #endif
  }

  #if os(iOS)
  @objc private func fire() { tick() }
  #endif

  func invalidate() {
    #if os(iOS)
    link?.invalidate()
    link = nil
    #else
    timer?.invalidate()
    timer = nil
    #endif
  }
}

/// Pixel size of a still with its EXIF orientation applied.
func engineImagePixelSize(path: String) -> CGSize? {
  #if os(iOS)
  guard let image = UIImage(contentsOfFile: path) else { return nil }
  return CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
  #else
  guard
    let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
    let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
    let w = props[kCGImagePropertyPixelWidth] as? CGFloat,
    let h = props[kCGImagePropertyPixelHeight] as? CGFloat
  else { return nil }
  // Orientations 5–8 turn the picture a quarter: width and height swap.
  let orientation = props[kCGImagePropertyOrientation] as? Int ?? 1
  return orientation >= 5 ? CGSize(width: h, height: w) : CGSize(width: w, height: h)
  #endif
}

/// The still's pixels, as stored (no orientation applied).
func engineCGImage(path: String) -> CGImage? {
  #if os(iOS)
  return UIImage(contentsOfFile: path)?.cgImage
  #else
  guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil) else {
    return nil
  }
  return CGImageSourceCreateImageAtIndex(source, 0, nil)
  #endif
}

/// The still's pixels turned upright (EXIF orientation applied).
func engineOrientedImage(path: String) -> CGImage? {
  #if os(iOS)
  guard let raw = UIImage(contentsOfFile: path) else { return nil }
  if raw.imageOrientation == .up { return raw.cgImage }
  // UIImage.cgImage ignores EXIF orientation — redraw it upright.
  let format = UIGraphicsImageRendererFormat.default()
  format.scale = 1
  format.opaque = true
  let renderer = UIGraphicsImageRenderer(size: raw.size, format: format)
  return renderer.image { _ in
    raw.draw(in: CGRect(origin: .zero, size: raw.size))
  }.cgImage
  #else
  guard
    let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
    let size = engineImagePixelSize(path: path)
  else { return nil }
  let options: [CFString: Any] = [
    kCGImageSourceCreateThumbnailFromImageAlways: true,
    kCGImageSourceCreateThumbnailWithTransform: true,
    kCGImageSourceThumbnailMaxPixelSize: Int(max(size.width, size.height)),
  ]
  return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
  #endif
}

/// JPEG bytes of [image].
func engineJPEGData(_ image: CGImage, quality: CGFloat) -> Data? {
  #if os(iOS)
  return UIImage(cgImage: image).jpegData(compressionQuality: quality)
  #else
  let data = NSMutableData()
  guard
    let dest = CGImageDestinationCreateWithData(
      data as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil)
  else { return nil }
  CGImageDestinationAddImage(
    dest, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
  return CGImageDestinationFinalize(dest) ? data as Data : nil
  #endif
}

/// A small opaque black PNG, [side]×[side] pixels.
func engineBlackPNG(side: Int) -> Data? {
  #if os(iOS)
  let format = UIGraphicsImageRendererFormat.default()
  format.scale = 1
  format.opaque = true
  let size = CGSize(width: side, height: side)
  let image = UIGraphicsImageRenderer(size: size, format: format).image { ctx in
    UIColor.black.setFill()
    ctx.fill(CGRect(origin: .zero, size: size))
  }
  return image.pngData()
  #else
  guard
    let ctx = CGContext(
      data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
  else { return nil }
  ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
  ctx.fill(CGRect(x: 0, y: 0, width: side, height: side))
  guard let image = ctx.makeImage() else { return nil }
  let data = NSMutableData()
  guard
    let dest = CGImageDestinationCreateWithData(
      data as CFMutableData, UTType.png.identifier as CFString, 1, nil)
  else { return nil }
  CGImageDestinationAddImage(dest, image, nil)
  return CGImageDestinationFinalize(dest) ? data as Data : nil
  #endif
}
