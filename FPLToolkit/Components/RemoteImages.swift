import ImageIO
import SwiftUI
import UIKit

/// Player photos and club logos. They come from our own API (`images/players/{id}`,
/// `images/clubs/{id}`), which serves API-Football's images, so the app still talks to nothing
/// else. The loader keeps a disk cache that follows the server's week-long caching, plus a
/// memory cache of images already shrunk to the size they're shown at.
actor ImageLoader {
    static let shared = ImageLoader()

    private enum Outcome: Sendable {
        case image(CGImage)
        case missing
        case failed
    }

    private let session: URLSession
    private var memory: [String: CGImage] = [:]
    private var missing: Set<URL> = []
    private var inFlight: [String: Task<Outcome, Never>] = [:]

    init() {
        let config = URLSessionConfiguration.default
        let directory = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appending(path: "images", directoryHint: .isDirectory)
        config.urlCache = URLCache(memoryCapacity: 4 << 20, diskCapacity: 64 << 20, directory: directory)
        config.requestCachePolicy = .useProtocolCachePolicy
        session = URLSession(configuration: config)
    }

    /// The image at `url` no wider than `maxPixels`, or nil when there isn't one (or the network
    /// failed: that isn't remembered, so the next view tries again).
    func image(at url: URL, maxPixels: Int) async -> CGImage? {
        let key = "\(url.absoluteString)#\(maxPixels)"
        if let hit = memory[key] { return hit }
        if missing.contains(url) { return nil }
        let task = inFlight[key] ?? Task { [session] in await Self.fetch(url, maxPixels: maxPixels, session: session) }
        inFlight[key] = task
        let outcome = await task.value
        inFlight[key] = nil
        switch outcome {
        case .image(let image):
            if memory.count > 600 { memory.removeAll(keepingCapacity: true) }
            memory[key] = image
            return image
        case .missing:
            missing.insert(url)
            return nil
        case .failed:
            return nil
        }
    }

    private static func fetch(_ url: URL, maxPixels: Int, session: URLSession) async -> Outcome {
        guard let (data, response) = try? await session.data(from: url),
              let status = (response as? HTTPURLResponse)?.statusCode else { return .failed }
        if status == 404 { return .missing }
        guard status == 200, let image = downsample(data, maxPixels: maxPixels) else { return .failed }
        return .image(image)
    }

    /// Decodes straight to the display size, so a 150 px photo in a 32 pt row costs 96 px.
    nonisolated static func downsample(_ data: Data, maxPixels: Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary)
        else { return nil }
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: max(1, maxPixels),
        ] as CFDictionary
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options)
    }
}

extension APIClient {
    /// A `photo` or `logo` path from the API (relative to the v1 base) as a full URL.
    func imageURL(_ path: String?) -> URL? {
        guard let path, !path.isEmpty else { return nil }
        return URL(string: path, relativeTo: baseURL)?.absoluteURL
    }
}

/// Loads one image for a view at its display size.
private struct RemoteImage: View {
    let path: String?
    let side: CGFloat
    let contentMode: ContentMode
    @Environment(\.displayScale) private var displayScale
    @State private var image: CGImage?

    var body: some View {
        Group {
            if let image {
                Image(decorative: image, scale: displayScale)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
            } else {
                Color.clear
            }
        }
        .frame(width: side, height: side)
        .task(id: path) {
            guard let url = APIClient.configured.imageURL(path) else {
                image = nil
                return
            }
            image = await ImageLoader.shared.image(at: url, maxPixels: Int((side * displayScale).rounded(.up)))
        }
    }
}

/// App Store Guideline 4.1(a) (Apple, Oct 2026): we hold no licence for player photographs or
/// club crests, so the app shows neither. A player is a neutral silhouette in a circle; a club is
/// the three-letter code already shown beside it. `path` and `clubLogo` are kept so call sites
/// don't change, and a licence can bring images back here in one place.
struct PlayerPhoto: View {
    let path: String?
    var clubLogo: String? = nil
    var size: CGFloat = 32
    /// Off when `size` already follows the text size (e.g. the pitch tiles' scaled circle).
    var scalesWithText = true
    @ScaledMetric(relativeTo: .body) private var unit: CGFloat = 1

    var body: some View {
        let side = scalesWithText ? (size * min(unit, 1.5)).rounded() : size
        ZStack {
            Circle().fill(ToolkitColor.raised)
            Image(systemName: "person.fill")
                .resizable()
                .scaledToFit()
                .frame(width: side * 0.5, height: side * 0.5)
                .foregroundStyle(ToolkitColor.secondaryText)
        }
        .frame(width: side, height: side)
        .overlay(Circle().strokeBorder(ToolkitColor.border, lineWidth: 0.5))
        .accessibilityHidden(true)
    }
}

/// Club crests aren't shown (Guideline 4.1(a); see PlayerPhoto). Nothing is drawn: the club's
/// code or name is always beside it.
struct ClubLogo: View {
    let clubId: Int?
    var size: CGFloat = 16

    var body: some View { EmptyView() }
}

/// The logo beside a line of text that starts with the club's short name
/// (e.g. "CHE · MID · £5.5"). Without a logo it's just the text.
struct ClubLabel: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let clubId: Int?
    let text: String
    var logoSize: CGFloat = 14

    var body: some View {
        // At the large sizes the text often wraps: the badge sits on its first line, not halfway
        // down the block.
        let layout = typeSize.stacksRows
            ? AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 4))
        layout {
            ClubLogo(clubId: clubId, size: logoSize)
                .alignmentGuide(.firstTextBaseline) { $0[.bottom] - $0.height * 0.15 }
            Text(typeSize.stacksRows ? Format.unbroken(text) : text)
        }
    }
}
