import ImageIO
import SwiftUI
import UIKit

/// Decodes animated GIF data into a UIImage animation (used for Plus GIF avatars).
enum GIFDecoder {
    static func isGIF(_ data: Data) -> Bool { data.starts(with: Array("GIF8".utf8)) }

    static func image(from data: Data) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let count = CGImageSourceGetCount(source)
        guard count > 1 else { return UIImage(data: data) }
        var frames: [UIImage] = []
        var duration: Double = 0
        for i in 0..<min(count, 300) {
            guard let cg = CGImageSourceCreateImageAtIndex(source, i, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary) else { continue }
            let props = CGImageSourceCopyPropertiesAtIndex(source, i, nil) as? [CFString: Any]
            let gif = props?[kCGImagePropertyGIFDictionary] as? [String: Any]
            let delay = (gif?[kCGImagePropertyGIFUnclampedDelayTime as String] as? Double) ?? (gif?[kCGImagePropertyGIFDelayTime as String] as? Double) ?? 0.1
            duration += max(delay, 0.02)
            frames.append(UIImage(cgImage: cg))
        }
        return UIImage.animatedImage(with: frames, duration: duration)
    }
}

@MainActor
final class RemoteImageCache {
    static let shared = RemoteImageCache()
    private var images: [URL: UIImage] = [:]

    func image(for url: URL) async -> UIImage? {
        if let cached = images[url] { return cached }
        let data: Data?
        if url.isFileURL { data = try? Data(contentsOf: url) } else { data = try? await URLSession.shared.data(from: url).0 }
        guard let data else { return nil }
        let image = GIFDecoder.isGIF(data) ? GIFDecoder.image(from: data) : UIImage(data: data)
        if let image { images[url] = image }
        return image
    }
}

struct AnimatedImageView: UIViewRepresentable {
    let image: UIImage
    var animate: Bool = !Theme.isUITest

    func makeUIView(context: Context) -> UIImageView {
        let v = UIImageView()
        v.contentMode = .scaleAspectFill
        v.clipsToBounds = true
        v.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        v.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        return v
    }

    func updateUIView(_ v: UIImageView, context: Context) {
        if animate { v.image = image } else { v.image = image.images?.first ?? image }
    }
}

/// Loads a remote/local image (GIF-aware) and shows it, with a placeholder while loading.
/// Pauses animated GIF avatars automatically when the system Reduce Motion setting is enabled.
struct RemoteImage<Placeholder: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let url: URL?
    @ViewBuilder var placeholder: () -> Placeholder
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            if let image { AnimatedImageView(image: image, animate: !Theme.isUITest && !reduceMotion) } else { placeholder() }
        }
        .task(id: url) {
            guard let url else { image = nil; return }
            image = await RemoteImageCache.shared.image(for: url)
        }
    }
}
