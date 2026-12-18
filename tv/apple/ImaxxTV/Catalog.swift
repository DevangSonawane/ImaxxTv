import Foundation
import SwiftUI

/// Mirrors shared/catalog.json (exported from the Flutter app by
/// tool/export_shared_test.dart). Replace with API calls when the backend
/// serves the catalogue.
struct Catalog: Decodable {
    let hero: [String]
    let rails: [Rail]
    let titles: [String: Title]

    struct Rail: Decodable, Identifiable {
        let id: String
        let title: String
        let style: String  // continue | top10 | large | poster | wide
        let items: [String]
    }

    func title(_ id: String) -> Title? { titles[id] }
    func items(_ rail: Rail) -> [Title] { rail.items.compactMap { titles[$0] } }
    var all: [Title] { titles.values.sorted { $0.id < $1.id } }

    static let shared: Catalog = {
        guard let url = Media.url("catalog.json"),
              let data = try? Data(contentsOf: url),
              let catalog = try? JSONDecoder().decode(Catalog.self, from: data)
        else {
            fatalError("Media/catalog.json missing — run tool/sync_tv_assets.sh from the repo root.")
        }
        return catalog
    }()
}

struct Title: Decodable, Identifiable, Hashable {
    let id: String
    let title: String
    let type: String
    let genres: [String]
    let year: Int
    let rating: String
    let duration: String
    let language: String
    let original: Bool
    let progress: Double
    let landscapeArt: String?
    let portraitArt: String?
    let posterHasTitle: Bool
    let trailer: String?
    let synopsis: String
    let starring: [String]
    let director: String?
    let palette: Palette

    struct Palette: Decodable, Hashable {
        let a: String
        let b: String
        let glow: String
    }

    var metaLine: String { [String(year), rating, duration, genres.prefix(3).joined(separator: " · ")].joined(separator: "   ") }
    var trailerURL: URL? { trailer.flatMap(Media.url) }
}

/// Bundled media (images, trailers, catalogue) copied into the app's Media
/// folder by tool/sync_tv_assets.sh.
enum Media {
    static func url(_ relative: String) -> URL? {
        let u = Bundle.main.bundleURL.appendingPathComponent("Media").appendingPathComponent(relative)
        return FileManager.default.fileExists(atPath: u.path) ? u : nil
    }

    static func image(_ relative: String?) -> UIImage? {
        guard let relative, let url = url(relative) else { return nil }
        return UIImage(contentsOfFile: url.path)
    }
}
