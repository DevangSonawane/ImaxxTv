import Foundation
import SwiftUI

/// Catalogue for the Apple TV app. Starts from the bundled `Media/catalog.json`
/// (exported from the Flutter app by tool/export_shared_test.dart) and switches
/// to the Catalogue API (CATALOGUE_API.md) once the API has published titles.
struct Catalog: Decodable {
    var hero: [String]
    var rails: [Rail]
    var titles: [String: Title]

    struct Rail: Decodable, Identifiable {
        let id: String
        let title: String
        let style: String  // continue | top10 | large | poster | wide
        let items: [String]
    }

    func title(_ id: String) -> Title? { titles[id] }
    func items(_ rail: Rail) -> [Title] { rail.items.compactMap { titles[$0] } }
    var all: [Title] { titles.values.filter { !$0.fromApi }.sorted { $0.id < $1.id } }

    static let bundled: Catalog = {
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
    var title: String
    let type: String
    var genres: [String]
    var year: Int
    var rating: String
    var duration: String
    var language: String
    let original: Bool
    var progress: Double
    var landscapeArt: String?
    var portraitArt: String?
    let posterHasTitle: Bool
    let trailer: String?
    var synopsis: String
    var starring: [String]
    var director: String?
    let palette: Palette

    // Catalogue API only (nil for bundled titles). Art fields above hold https URLs then.
    var slug: String?
    var bannerArt: String?
    var hasTrailer: Bool?
    var rank: Int?

    struct Palette: Decodable, Hashable {
        let a: String
        let b: String
        let glow: String
    }

    var fromApi: Bool { slug != nil }
    var isSeries: Bool { type == "show" }
    var canPlay: Bool { fromApi || trailer != nil }

    var metaLine: String {
        [year > 0 ? String(year) : "", rating, duration, genres.prefix(3).joined(separator: " · ")]
            .filter { !$0.isEmpty }.joined(separator: "   ")
    }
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
        guard let relative, !isRemote(relative), let url = url(relative) else { return nil }
        return UIImage(contentsOfFile: url.path)
    }

    static func isRemote(_ path: String?) -> Bool { path?.hasPrefix("http") == true }
}

// MARK: - Catalogue API

struct APIError: Error, LocalizedError {
    let code: String
    let message: String
    var errorDescription: String? { message }
}

/// Logged-out calls of the Catalogue API (no TV sign-in yet, so no X-Profile-Id
/// and no /me endpoints): home, title page, episodes, similar, trailer, search.
enum CatalogueAPI {
    static let base = URL(string: "https://imaxx-api-746079734000.asia-south1.run.app/api/v1")!

    private struct Envelope<T: Decodable>: Decodable {
        let success: Bool
        let data: T?
        let error: Err?
        struct Err: Decodable { let code: String; let message: String }
    }

    static func get<T: Decodable>(_ path: String, _ query: [String: String] = [:], as: T.Type) async throws -> T {
        var c = URLComponents(url: base.appendingPathComponent(path), resolvingAgainstBaseURL: false)!
        if !query.isEmpty { c.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) } }
        var req = URLRequest(url: c.url!, timeoutInterval: 15)
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        let data: Data
        do {
            (data, _) = try await URLSession.shared.data(for: req)
        } catch {
            throw APIError(code: "NETWORK_ERROR", message: "Could not reach IMAXX TV.")
        }
        guard let env = try? JSONDecoder().decode(Envelope<T>.self, from: data) else {
            throw APIError(code: "INTERNAL_ERROR", message: "Something went wrong. Please try again.")
        }
        if env.success, let d = env.data { return d }
        throw APIError(code: env.error?.code ?? "INTERNAL_ERROR", message: env.error?.message ?? "Something went wrong.")
    }

    struct Card: Decodable {
        let id: String
        let type: String
        let title: String
        let slug: String?
        let shortSynopsis: String?
        let ageRating: String?
        let releaseYear: Int?
        let posterUrl: String?
        let thumbnailUrl: String?
        let bannerUrl: String?
        let imageUrl: String?
        let rank: Int?
        let resume: Resume?
        struct Resume: Decodable { let progressPercent: Int? }
    }

    struct Row: Decodable {
        let id: String
        let type: String
        let title: String?
        let cardStyle: String?
        let items: [Card]
    }

    struct HomeFeed: Decodable { let rows: [Row] }
    struct CardPage: Decodable { let items: [Card]; let total: Int? }

    struct Named: Decodable { let name: String }
    struct Crew: Decodable { let name: String; let role: String? }
    struct Season: Decodable { let seasonNumber: Int; let episodeCount: Int? }
    struct Detail: Decodable {
        let id: String
        let synopsis: String?
        let durationSeconds: Int?
        let genres: [Named]?
        let cast: [Crew]?
        let crew: [Crew]?
        let originalLanguage: Named?
        let hasTrailer: Bool?
        let seasons: [Season]?
        let bannerUrl: String?
    }

    struct Episode: Decodable, Identifiable, Hashable {
        let id: String
        let episodeNumber: Int
        let title: String
        let durationSeconds: Int?
        let thumbnailUrl: String?
        let isFree: Bool?
    }
    struct Episodes: Decodable { let episodes: [Episode] }
    struct Trailer: Decodable { let hlsUrl: String }

    static let ratings = ["U": "U", "UA7": "U/A 7+", "UA13": "U/A 13+", "UA16": "U/A 16+", "A": "A"]
    static let palettes = [
        Title.Palette(a: "#3A1C0E", b: "#0E0806", glow: "#FFA642"), Title.Palette(a: "#0D2640", b: "#05090F", glow: "#4FB3FF"),
        Title.Palette(a: "#3B0E1E", b: "#0D0408", glow: "#FF4D6D"), Title.Palette(a: "#14321F", b: "#040A06", glow: "#6BE39A"),
    ]

    static func title(from c: Card) -> Title {
        let seed = c.id.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0x7fffffff }
        return Title(
            id: c.id, title: c.title, type: c.type == "series" ? "show" : "movie", genres: [], year: c.releaseYear ?? 0,
            rating: ratings[c.ageRating ?? ""] ?? "", duration: "", language: "", original: false,
            progress: Double(c.resume?.progressPercent ?? 0) / 100,
            landscapeArt: c.imageUrl ?? c.thumbnailUrl ?? c.bannerUrl, portraitArt: c.posterUrl, posterHasTitle: false,
            trailer: nil, synopsis: c.shortSynopsis ?? "", starring: [], director: nil,
            palette: palettes[seed % palettes.count], slug: c.slug ?? c.id, bannerArt: c.imageUrl ?? c.bannerUrl,
            hasTrailer: nil, rank: c.rank)
    }
}

/// What a Play button opens: an HLS link from the API or a bundled file.
struct PlayItem: Identifiable {
    let id = UUID()
    let url: URL
    let label: String
}

@MainActor
final class CatalogStore: ObservableObject {
    static let shared = CatalogStore()

    @Published private(set) var catalog = Catalog.bundled
    /// True once the API catalogue replaced the bundled one.
    @Published private(set) var live = false

    /// `GET /home?platform=tv`; falls back to the newest titles, or stays bundled while the API has none.
    func loadHome() async {
        do {
            let feed = try await CatalogueAPI.get("/home", ["page": "home", "platform": "tv"], as: CatalogueAPI.HomeFeed.self)
            var titles: [String: Title] = [:]
            var hero: [String] = []
            var rails: [Catalog.Rail] = []
            for row in feed.rows where !row.items.isEmpty {
                let ids = row.items.map { c -> String in titles[c.id] = CatalogueAPI.title(from: c); return c.id }
                if row.type == "hero_banner" { hero += ids; continue }
                let style = row.type == "continue_watching" ? "continue"
                    : (row.type == "top10" || row.cardStyle == "numbered") ? "top10"
                    : row.cardStyle == "landscape" ? "wide" : "poster"
                rails.append(Catalog.Rail(id: row.id, title: row.title ?? "", style: style, items: ids))
            }
            if rails.isEmpty && hero.isEmpty {
                let page = try await CatalogueAPI.get("/browse", ["limit": "24"], as: CatalogueAPI.CardPage.self)
                guard !page.items.isEmpty else { return }
                let ids = page.items.map { c -> String in titles[c.id] = CatalogueAPI.title(from: c); return c.id }
                rails = [Catalog.Rail(id: "newest", title: "New on IMAXX", style: "poster", items: ids)]
            }
            if hero.isEmpty { hero = Array((rails.first?.items ?? []).prefix(5)) }
            catalog = Catalog(hero: hero, rails: rails, titles: catalog.titles.merging(titles) { _, new in new })
            live = true
        } catch {
            // Offline or API without titles: keep the bundled catalogue.
        }
    }

    /// `GET /titles/{slug}` (+ episodes of the first season for series).
    func detail(_ t: Title) async throws -> (Title, [CatalogueAPI.Episode]) {
        guard let slug = t.slug else { return (t, []) }
        let d = try await CatalogueAPI.get("/titles/\(slug)", as: CatalogueAPI.Detail.self)
        var x = t
        x.synopsis = d.synopsis ?? t.synopsis
        x.genres = (d.genres ?? []).map(\.name)
        x.starring = (d.cast ?? []).map(\.name)
        let directors = (d.crew ?? []).filter { $0.role == "director" }.map(\.name)
        x.director = directors.isEmpty ? nil : directors.joined(separator: ", ")
        x.language = d.originalLanguage?.name ?? ""
        x.hasTrailer = d.hasTrailer ?? false
        if let b = d.bannerUrl { x.bannerArt = b; x.landscapeArt = b }
        let seasons = d.seasons ?? []
        if x.isSeries {
            x.duration = seasons.isEmpty ? "" : "\(seasons.count) Season\(seasons.count == 1 ? "" : "s")"
        } else if let s = d.durationSeconds {
            x.duration = s >= 3600 ? "\(s / 3600)h \((s % 3600) / 60)m" : "\(s / 60)m"
        }
        catalog.titles[x.id] = x
        guard x.isSeries, let first = seasons.first else { return (x, []) }
        let eps = try? await CatalogueAPI.get(
            "/titles/\(slug)/seasons/\(first.seasonNumber)/episodes", as: CatalogueAPI.Episodes.self)
        return (x, eps?.episodes ?? [])
    }

    /// "More like this": API `/similar`, or bundled titles sharing a genre.
    func similar(_ t: Title) async -> [Title] {
        guard t.fromApi else {
            let all = catalog.all.filter { $0.id != t.id }
            let close = all.filter { !Set($0.genres).isDisjoint(with: t.genres) }
            return close.isEmpty ? all : close
        }
        // The doc says "up to 20 cards": accept a bare list or { items }.
        if let list = try? await CatalogueAPI.get("/titles/\(t.id)/similar", as: [CatalogueAPI.Card].self) {
            return list.map(CatalogueAPI.title(from:))
        }
        let page = try? await CatalogueAPI.get("/titles/\(t.id)/similar", as: CatalogueAPI.CardPage.self)
        return (page?.items ?? []).map(CatalogueAPI.title(from:))
    }

    /// The trailer (signed HLS, valid 4 h, fetched fresh each time) or the bundled file.
    /// The main video needs the playback API (Part 8); Play opens the trailer until then.
    func playItem(for t: Title) async throws -> PlayItem? {
        guard t.fromApi else { return t.trailerURL.map { PlayItem(url: $0, label: t.title) } }
        do {
            let tr = try await CatalogueAPI.get("/titles/\(t.id)/trailer", as: CatalogueAPI.Trailer.self)
            return URL(string: tr.hlsUrl).map { PlayItem(url: $0, label: "\(t.title) · Trailer") }
        } catch let e as APIError where e.code == "TRAILER_NOT_FOUND" {
            return nil
        }
    }

    /// API `GET /search` (2+ characters), or the bundled titles filtered on title, genre and cast.
    func search(_ query: String) async throws -> [Title] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard live else {
            let s = q.lowercased()
            guard !s.isEmpty else { return catalog.all }
            return catalog.all.filter {
                $0.title.lowercased().contains(s) || $0.genres.contains { $0.lowercased().contains(s) }
                    || $0.starring.contains { $0.lowercased().contains(s) }
            }
        }
        guard q.count >= 2 else { return [] }
        let page = try await CatalogueAPI.get(
            "/search", ["q": String(q.prefix(100)), "limit": "40"], as: CatalogueAPI.CardPage.self)
        return page.items.map(CatalogueAPI.title(from:))
    }
}
