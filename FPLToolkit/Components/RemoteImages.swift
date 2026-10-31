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
/// club crests, so the app shows neither. A player is his club's shirt (Dan, 31 Oct): an original,
/// logo-free illustration from `TeamKits.xcassets` (the shirt pack of 29 Sep 2026: no crests,
/// sponsors or supplier marks), chosen by the club's FPL code. A club the pack doesn't know gets
/// the colour-drawn `KitShirt`; an unknown club gets the grey shirt. The club's three-letter code
/// is always shown beside it. `path` is kept so a licence can bring photographs back here in one
/// place.
struct PlayerPhoto: View {
    let path: String?
    var clubId: Int? = nil
    var size: CGFloat = 32
    /// Off when `size` already follows the text size (e.g. the pitch tiles).
    var scalesWithText = true
    /// Optional: a share image rendered outside the app's environment still draws a shirt.
    @Environment(AppModel.self) private var appModel: AppModel?
    @ScaledMetric(relativeTo: .body) private var unit: CGFloat = 1

    var body: some View {
        let side = scalesWithText ? (size * min(unit, 1.5)).rounded() : size
        let club = appModel?.club(clubId)
        Group {
            if let asset = KitAsset.name(for: club, micro: side <= 28) {
                Image(asset).renderingMode(.original).resizable().scaledToFit()
            } else if let colors = club?.colors {
                KitShirt(colors: colors, size: side * 0.87)
            } else {
                Image(KitAsset.unknown).renderingMode(.original).resizable().scaledToFit()
            }
        }
        .frame(width: side, height: side)
        .accessibilityHidden(true)
    }
}

/// The shirt pack's image sets (`TeamKits.xcassets`), keyed by FPL's club code
/// (`Bootstrap.Club.shortName`). `micro` is the variant without fine trim, for 28 pt and under.
enum KitAsset {
    static let unknown = "kit_unknown"

    /// 2026/27. A promoted club without a row falls back to `KitShirt` in its colours; add the
    /// club here once its shirt is in the pack.
    static let keys: [String: String] = [
        "ARS": "arsenal", "AVL": "aston_villa", "BOU": "bournemouth", "BRE": "brentford",
        "BHA": "brighton", "CHE": "chelsea", "COV": "coventry", "CRY": "crystal_palace",
        "EVE": "everton", "FUL": "fulham", "HUL": "hull", "IPS": "ipswich", "LEE": "leeds",
        "LIV": "liverpool", "MCI": "manchester_city", "MUN": "manchester_united",
        "NEW": "newcastle", "NFO": "nottingham_forest", "SUN": "sunderland", "TOT": "tottenham",
    ]

    static func name(for club: Bootstrap.Club?, micro: Bool) -> String? {
        guard let club, let key = keys[club.shortName.uppercased()] else { return nil }
        return "kit_\(key)_\(micro ? "micro" : "home")"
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
