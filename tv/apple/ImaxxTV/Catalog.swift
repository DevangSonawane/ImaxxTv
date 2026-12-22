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
        var subtitle: String?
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
    var resume: CatalogueAPI.Resume?
    var inList: Bool?
    var comingSoon: Bool?
    var score: CatalogueAPI.Score?
    var myReview: CatalogueAPI.Review?
    var categories: [CatalogueAPI.Ref]?
    var people: [CatalogueAPI.PersonRef]?

    struct Palette: Decodable, Hashable {
        let a: String
        let b: String
        let glow: String
    }

    var fromApi: Bool { slug != nil }
    var isSeries: Bool { type == "show" }
    var canPlay: Bool { (fromApi && comingSoon != true) || trailer != nil }
    /// "Resume S1 E3" / "Resume" / "Play".
    var playLabel: String {
        guard fromApi else { return progress > 0 ? "Resume" : "Play Trailer" }
        let episode = resume?.label.map { " \($0)" } ?? ""
        return ((resume?.positionSeconds ?? 0) > 0 ? "Resume" : "Play") + episode
    }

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
    /// HTTP status; 0 when the API couldn't be reached.
    var status = -1
    var attemptsLeft: Int?
    /// Ways to unlock the title, with `402 PAYMENT_REQUIRED`.
    var options: PaywallOptions?
    /// Who is watching, with `409 SCREEN_LIMIT_REACHED`.
    var devices: [ActiveDevice]?
    var errorDescription: String? { message }
}

/// Catalogue, playback and /me calls. Browsing works signed out; once `TVSession` has a
/// sign-in and a profile, each call carries its token and X-Profile-Id.
enum CatalogueAPI {
    static let base = URL(string: "https://imaxx-api-746079734000.asia-south1.run.app/api/v1")!

    private struct Envelope<T: Decodable>: Decodable {
        let success: Bool
        let data: T?
        let error: Err?
        struct Err: Decodable {
            let code: String
            let message: String
            let details: Details?
            struct Details: Decodable {
                let attemptsLeft: Int?
                let options: PaywallOptions?
                let devices: [ActiveDevice]?
                private enum K: String, CodingKey { case attemptsLeft, options, activeDevices }
                init(from d: Decoder) throws {
                    attemptsLeft = try? d.container(keyedBy: K.self).decode(Int.self, forKey: .attemptsLeft)
                    options = try? d.container(keyedBy: K.self).decode(PaywallOptions.self, forKey: .options)
                    devices = try? d.container(keyedBy: K.self).decode([ActiveDevice].self, forKey: .activeDevices)
                }
            }
        }
    }

    /// For calls whose answer doesn't matter.
    struct Empty: Decodable { init() {}; init(from _: Decoder) throws {} }

    private static let deadSession: Set = [
        "UNAUTHORIZED", "INVALID_TOKEN", "SESSION_REVOKED", "REFRESH_TOKEN_EXPIRED", "INVALID_REFRESH_TOKEN",
    ]

    static func get<T: Decodable>(_ path: String, _ query: [String: String] = [:], as type: T.Type) async throws -> T {
        try await send("GET", path, query, as: type)
    }

    /// Sends with the session's token; refreshes once on `TOKEN_EXPIRED`, and tells the session
    /// when the sign-in is gone or the profile needs its PIN again.
    static func send<T: Decodable>(
        _ method: String, _ path: String, _ query: [String: String] = [:], body: [String: Any]? = nil,
        auth: Bool = true, as type: T.Type
    ) async throws -> T {
        let payload = try body.map { try JSONSerialization.data(withJSONObject: $0) }
        let headers = auth ? await TVSession.shared.headers : [:]
        do {
            return try await perform(method, path, query, payload, headers, as: type)
        } catch let e as APIError where !headers.isEmpty {
            if e.status == 401, e.code == "TOKEN_EXPIRED" {
                if try await TVSession.shared.refresh() {
                    return try await perform(method, path, query, payload, TVSession.shared.headers, as: type)
                }
                await TVSession.shared.expire()
            } else if e.status == 401, deadSession.contains(e.code) {
                await TVSession.shared.expire()
            } else if e.code == "ACCOUNT_BLOCKED" {
                await TVSession.shared.expire("This account is blocked. Please contact support.")
            } else if e.code == "PROFILE_LOCKED", !path.hasPrefix("/profiles") {
                await TVSession.shared.locked()
            }
            throw e
        }
    }

    private static func perform<T: Decodable>(
        _ method: String, _ path: String, _ query: [String: String], _ body: Data?, _ headers: [String: String],
        as type: T.Type
    ) async throws -> T {
        var c = URLComponents(url: base.appendingPathComponent(path), resolvingAgainstBaseURL: false)!
        if !query.isEmpty { c.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) } }
        var req = URLRequest(url: c.url!, timeoutInterval: 15)
        req.httpMethod = method
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        headers.forEach { req.setValue($1, forHTTPHeaderField: $0) }
        if let body {
            req.httpBody = body
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let data: Data, response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: req)
        } catch let e as URLError where e.code == .cancelled {
            throw CancellationError()
        } catch {
            throw APIError(code: "NETWORK_ERROR", message: "Could not reach IMAXX TV.", status: 0)
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? -1
        guard let env = try? JSONDecoder().decode(Envelope<T>.self, from: data) else {
            throw APIError(code: "BAD_RESPONSE", message: "Something went wrong. Please try again.", status: status)
        }
        if env.success {
            if let d = env.data { return d }
            if let none = Empty() as? T { return none }
        }
        if env.error?.code == "MAINTENANCE" { await AppStatus.shared.maintenance(env.error?.message) }
        throw APIError(code: env.error?.code ?? "BAD_RESPONSE", message: env.error?.message ?? "Something went wrong.",
                       status: status, attemptsLeft: env.error?.details?.attemptsLeft, options: env.error?.details?.options,
                       devices: env.error?.details?.devices)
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
        let publishAt: String?
    }

    struct Resume: Decodable, Hashable {
        let episodeId: String?
        let seasonNumber: Int?
        let episodeNumber: Int?
        let positionSeconds: Int?
        let progressPercent: Int?
        /// "S1 E3" for series.
        var label: String? {
            guard let seasonNumber, let episodeNumber else { return nil }
            return "S\(seasonNumber) E\(episodeNumber)"
        }
    }

    struct Row: Decodable {
        let id: String
        let type: String
        let title: String?
        let subtitle: String?
        let cardStyle: String?
        let items: [Card]
    }

    struct HomeFeed: Decodable { let rows: [Row] }
    struct CardPage: Decodable { let items: [Card]; let total: Int? }

    struct Named: Decodable { let name: String }
    struct Crew: Decodable { let personId: String?; let name: String; let role: String? }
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
        let isComingSoon: Bool?
        let categories: [Ref]?
        let rating: Score?
        let viewer: Viewer?
        struct Viewer: Decodable { let inWatchlist: Bool?; let resume: Resume?; let myReview: Review? }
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

    /// `GET …/play`. The stream carries its own audio and subtitle tracks.
    struct Play: Decodable {
        let sessionId: String?
        let session: Session?
        let stream: Stream
        let resume: Resume?
        let heartbeatIntervalSeconds: Double?
        let markers: Markers?
        let nextEpisode: Next?
        struct Markers: Decodable { let introStartSeconds: Double?; let introEndSeconds: Double?; let creditsStartSeconds: Double? }
        struct Next: Decodable { let id: String; let seasonNumber: Int; let episodeNumber: Int }
        struct Session: Decodable { let id: String? }
        struct Stream: Decodable { let hlsUrl: String }
    }
    struct InList: Decodable { let inWatchlist: Bool? }

    /// ISO dates come with or without fractional seconds.
    static func isFuture(_ iso: String?) -> Bool {
        guard let iso else { return false }
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return (f.date(from: iso) ?? ISO8601DateFormatter().date(from: iso) ?? .distantPast) > .now
    }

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
            hasTrailer: nil, rank: c.rank, resume: c.resume, comingSoon: isFuture(c.publishAt))
    }
}

/// What a Play button opens: an HLS link from the API or a bundled file.
struct PlayItem: Identifiable {
    let id = UUID()
    let url: URL
    let label: String
    /// Main video only: what to report progress for, where to start, the session to keep alive.
    var title: Title?
    var episode: PlayEpisode?
    var startAt = 0
    var sessionId: String?
    var beat = 60.0
    var markers: CatalogueAPI.Play.Markers?
    var next: PlayEpisode?
}

/// The episode a Play button is for; `label` is "S1 E3".
struct PlayEpisode: Hashable {
    let id: String
    let label: String
}

@MainActor
final class CatalogStore: ObservableObject {
    static let shared = CatalogStore()

    @Published private(set) var catalog = Catalog.bundled
    /// True once the API catalogue replaced the bundled one.
    @Published private(set) var live = false
    /// Ticks when a main video closed and its position is saved, so pages can refresh Resume.
    @Published private(set) var watched = 0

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
                rails.append(Catalog.Rail(id: row.id, title: row.title ?? "", style: style, items: ids, subtitle: row.subtitle))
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

    /// `GET /titles/{slug}` and, for series, its seasons.
    func detail(_ t: Title) async throws -> (Title, [CatalogueAPI.Season]) {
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
        x.score = d.rating
        x.categories = d.categories
        var seen = Set<String>()
        x.people = ((d.cast ?? []) + (d.crew ?? [])).compactMap { c in
            guard let id = c.personId, seen.insert(id).inserted else { return nil }
            return CatalogueAPI.PersonRef(id: id, name: c.name)
        }
        if let v = d.viewer { x.inList = v.inWatchlist; x.resume = v.resume; x.myReview = v.myReview }
        if let soon = d.isComingSoon { x.comingSoon = soon }
        let seasons = d.seasons ?? []
        if x.isSeries {
            x.duration = seasons.isEmpty ? "" : "\(seasons.count) Season\(seasons.count == 1 ? "" : "s")"
        } else if let s = d.durationSeconds {
            x.duration = s >= 3600 ? "\(s / 3600)h \((s % 3600) / 60)m" : "\(s / 60)m"
        }
        catalog.titles[x.id] = x
        return (x, x.isSeries ? seasons : [])
    }

    func episodes(_ t: Title, season: Int) async throws -> [CatalogueAPI.Episode] {
        guard let slug = t.slug else { return [] }
        return try await CatalogueAPI.get("/titles/\(slug)/seasons/\(season)/episodes", as: CatalogueAPI.Episodes.self).episodes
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

    /// What Play opens: the main video (signed HLS, 6 h) at the resume point. A series without an
    /// [episode] plays the one to resume, else its first. Bundled titles only have trailers.
    /// `SIGN_IN_REQUIRED` without a profile; `402` when the plan doesn't cover it.
    func playItem(for t: Title, episode: PlayEpisode? = nil) async throws -> PlayItem? {
        guard t.fromApi else { return try await trailerItem(for: t) }
        guard TVSession.shared.profile != nil else {
            throw APIError(code: "SIGN_IN_REQUIRED", message: "Sign in to watch \(t.title).", status: 401)
        }
        var episode = episode
        if t.isSeries, episode == nil {
            let (d, seasons) = try await detail(t)
            if let id = d.resume?.episodeId {
                episode = PlayEpisode(id: id, label: d.resume?.label ?? "")
            } else {
                for s in seasons {
                    guard let first = try await episodes(t, season: s.seasonNumber).first else { continue }
                    episode = PlayEpisode(id: first.id, label: "S\(s.seasonNumber) E\(first.episodeNumber)")
                    break
                }
            }
            guard episode != nil else { return nil }
        }
        let path = episode.map { "/episodes/\($0.id)/play" } ?? "/titles/\(t.id)/play"
        let p = try await CatalogueAPI.get(path, as: CatalogueAPI.Play.self)
        guard let url = URL(string: p.stream.hlsUrl) else { return nil }
        return PlayItem(
            url: url, label: [t.title, episode?.label ?? ""].filter { !$0.isEmpty }.joined(separator: " · "), title: t,
            episode: episode, startAt: p.resume?.positionSeconds ?? 0, sessionId: p.sessionId ?? p.session?.id,
            beat: max(5, p.heartbeatIntervalSeconds ?? 60), markers: p.markers,
            next: p.nextEpisode.map { PlayEpisode(id: $0.id, label: "S\($0.seasonNumber) E\($0.episodeNumber)") })
    }

    // MARK: While a main video plays

    /// Every ~15 s, and on pause and exit.
    func saveProgress(_ item: PlayItem, position: Double, duration: Double) async {
        guard let t = item.title, duration.isFinite, duration > 0, position.isFinite else { return }
        var body: [String: Any] = ["titleId": t.id, "positionSeconds": Int(position), "durationSeconds": Int(duration)]
        if let e = item.episode { body["episodeId"] = e.id }
        _ = try? await CatalogueAPI.send("PUT", "/me/progress", body: body, as: CatalogueAPI.Empty.self)
    }

    /// Every `item.beat` seconds while the player is open. False on `410 SESSION_ENDED`: play again.
    func heartbeat(_ item: PlayItem) async -> Bool {
        guard let id = item.sessionId else { return true }
        do {
            _ = try await CatalogueAPI.send("POST", "/playback/sessions/\(id)/heartbeat", as: CatalogueAPI.Empty.self)
        } catch let e as APIError where e.status == 410 { return false } catch {}
        return true
    }

    func endSession(_ item: PlayItem) async {
        guard let id = item.sessionId else { return }
        _ = try? await CatalogueAPI.send("DELETE", "/playback/sessions/\(id)", as: CatalogueAPI.Empty.self)
    }

    func didWatch() { watched += 1 }

    // MARK: My space

    struct MySpace { var resume: [Title] = []; var list: [Title] = []; var history: [Title] = [] }

    func mySpace() async -> MySpace {
        func cards(_ path: String) async -> [Title] {
            if let page = try? await CatalogueAPI.get(path, ["limit": "40"], as: CatalogueAPI.CardPage.self) {
                return page.items.map(CatalogueAPI.title(from:))
            }
            return []
        }
        let cw: [Title]
        // Continue watching may be a bare list or { items }.
        if let list = try? await CatalogueAPI.get("/me/continue-watching", ["limit": "20"], as: [CatalogueAPI.Card].self) {
            cw = list.map(CatalogueAPI.title(from:))
        } else { cw = await cards("/me/continue-watching") }
        return MySpace(resume: cw, list: await cards("/me/watchlist"), history: await cards("/me/history"))
    }

    /// Returns whether the title is in my list now.
    func setInList(_ t: Title, _ on: Bool) async throws -> Bool {
        let r = try await CatalogueAPI.send(on ? "PUT" : "DELETE", "/me/watchlist/\(t.id)", as: CatalogueAPI.InList.self)
        return r.inWatchlist ?? on
    }

    /// The trailer (signed HLS, valid 4 h, fetched fresh each time) or the bundled file.
    func trailerItem(for t: Title) async throws -> PlayItem? {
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
