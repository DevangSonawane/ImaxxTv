import SwiftUI

// The rest of APP_API.md on Apple TV: maintenance / update, screen limit, ratings, problem
// reports, browse grid, people, notifications, help and legal pages. Mirrors lib/ui/tv/screens.

/// Pages a NavigationStack can push.
enum Page: Hashable {
    case title(Title)
    case browse(String, [String: String])
    case person(CatalogueAPI.PersonRef)
    case inbox
    case help
    case plans
    case text(AppStatus.PageRef)
}

struct PageView: View {
    let page: Page
    let open: (Page) -> Void

    var body: some View {
        switch page {
        case .title(let t): DetailsView(title: t, open: open)
        case .browse(let name, let filter): BrowseView(name: name, filter: filter, open: open)
        case .person(let p): PersonView(person: p, open: open)
        case .inbox: InboxView(open: open)
        case .help: HelpView(open: open)
        case .plans: PlansView()
        case .text(let p): TextPageView(page: p)
        }
    }
}

// MARK: - App status

/// `GET /app/config`: maintenance and forced updates cover the app; support and legal pages are for Help.
@MainActor
final class AppStatus: ObservableObject {
    static let shared = AppStatus()
    static let version = "1.0.0"

    struct PageRef: Decodable, Hashable { let slug: String; let title: String }
    struct Support: Decodable {
        var email: String?, phone: String?, whatsapp: String?, hours: String?
        var lines: [String] {
            [("Email", email), ("Phone", phone), ("WhatsApp", whatsapp), ("Hours", hours)]
                .compactMap { name, v in v.flatMap { $0.isEmpty ? nil : "\(name): \($0)" } }
        }
    }
    struct Config: Decodable {
        struct Maintenance: Decodable { let enabled: Bool?; let message: String? }
        struct Update: Decodable { let required: Bool?; let available: Bool?; let latestVersion: String? }
        var maintenance: Maintenance?
        var update: Update?
        var support: Support?
        var pages: [PageRef] = []

        init() {}
        private enum Keys: String, CodingKey { case maintenance, update, support, pages }
        /// One odd field must not hide the rest.
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: Keys.self)
            maintenance = try? c.decode(Maintenance.self, forKey: .maintenance)
            update = try? c.decode(Update.self, forKey: .update)
            support = try? c.decode(Support.self, forKey: .support)
            pages = (try? c.decode([PageRef].self, forKey: .pages)) ?? []
        }
    }
    struct Cover: Equatable { let title: String; let text: String }

    @Published private(set) var config = Config()
    @Published private(set) var cover: Cover?

    /// Failures keep what is known: the app must start without it.
    func load() async {
        guard let c = try? await CatalogueAPI.get(
            "/app/config", ["platform": "tvos", "version": Self.version], as: Config.self) else { return }
        config = c
        if c.maintenance?.enabled == true {
            maintenance(c.maintenance?.message)
        } else if c.update?.required == true {
            cover = Cover(title: "Update IMAXX TV",
                          text: "This version no longer works. Open the App Store on this Apple TV and update IMAXX TV to keep watching.")
        } else { cover = nil }
    }

    /// `503 MAINTENANCE` from any call.
    func maintenance(_ message: String?) {
        let text = message.flatMap { $0.isEmpty ? nil : $0 } ?? "IMAXX TV is being updated. Please try again in a little while."
        let new = Cover(title: "We'll be back soon", text: text)
        if cover != new { cover = new }
    }
}

struct StatusCover: View {
    let cover: AppStatus.Cover

    var body: some View {
        VStack(spacing: 36) {
            Text(cover.title).font(.system(size: 64, weight: .heavy)).foregroundStyle(Theme.text)
            Text(cover.text).font(.system(size: 30)).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
            GoldButton(label: "Try again", systemImage: "arrow.clockwise") { Task { await AppStatus.shared.load() } }
        }
        .padding(Theme.safeX)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.bg)
    }
}

/// "Autoplay next episode", kept on this Apple TV.
enum PlaySettings {
    static let autoplayKey = "autoplayNext"
    static var autoplay: Bool { UserDefaults.standard.object(forKey: autoplayKey) as? Bool ?? true }
}

// MARK: - Screen limit (409)

/// A device in use, from `details.activeDevices`.
struct ActiveDevice: Decodable, Identifiable {
    let id: String
    let name: String
    let watching: String?

    private enum Keys: String, CodingKey { case deviceId, id, deviceName, name, platform, title }
    private struct Playing: Decodable { let title: String? }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        func text(_ k: Keys) -> String? { try? c.decode(String.self, forKey: k) }
        guard let id = text(.deviceId) ?? text(.id) else {
            throw DecodingError.keyNotFound(Keys.deviceId, .init(codingPath: decoder.codingPath, debugDescription: "no device id"))
        }
        self.id = id
        name = text(.deviceName) ?? text(.name) ?? text(.platform) ?? "Device"
        watching = text(.title) ?? (try? c.decode(Playing.self, forKey: .title))?.title
    }

    /// `DELETE /playback/devices/{id}`: frees its screen.
    func stop() async throws {
        _ = try await CatalogueAPI.send("DELETE", "/playback/devices/\(id)", as: CatalogueAPI.Empty.self)
    }
}

struct ScreenLimit: Identifiable {
    let id = UUID()
    let devices: [ActiveDevice]
    let retry: @MainActor () -> Void
}

/// "Too many screens": stop one, then the title plays.
struct ScreenLimitView: View {
    let limit: ScreenLimit
    @ObservedObject private var session = TVSession.shared
    @State private var error = ""

    var body: some View {
        ListPage(title: "Too many screens", note: "Your plan's screens are all in use. Stop one to watch here.") {
            ForEach(limit.devices) { d in
                RowButton(title: d.name, note: d.watching, value: "Stop") {
                    Task {
                        do {
                            try await d.stop()
                            again()
                        } catch { self.error = error.localizedDescription }
                    }
                }
            }
            RowButton(title: "Try again") { again() }
            RowButton(title: "Not now") { session.screenLimit = nil }
            Text(error).font(.system(size: 24)).foregroundStyle(.red)
        }
        .background(Theme.bg)
    }

    private func again() {
        session.freed = limit
        session.screenLimit = nil
    }
}

// MARK: - Ratings and reports

extension CatalogueAPI {
    struct Ref: Decodable, Hashable { let name: String; let slug: String }
    struct PersonRef: Hashable, Decodable { let id: String; let name: String }
    struct Score: Decodable, Hashable {
        let average: Double?
        let count: Int?
        /// "★ 4.3 (8)"; nil before the first rating.
        var label: String? {
            guard let average, let count, count > 0 else { return nil }
            return "★ \(String(format: "%.1f", average)) (\(count))"
        }
    }
    struct Review: Decodable, Hashable { let rating: Int; let body: String? }
}

enum ReportReason: String, CaseIterable, Identifiable {
    case not_playing, buffering, audio_out_of_sync, wrong_subtitles, wrong_audio_language, poor_quality
    case inappropriate_content, wrong_information, other
    var id: String { rawValue }

    var label: String {
        switch self {
        case .not_playing: "It doesn't play"
        case .buffering: "It keeps buffering"
        case .audio_out_of_sync: "Sound is out of sync"
        case .wrong_subtitles: "Subtitles are wrong"
        case .wrong_audio_language: "Wrong audio language"
        case .poor_quality: "Poor picture quality"
        case .inappropriate_content: "Inappropriate content"
        case .wrong_information: "Wrong title information"
        case .other: "Something else"
        }
    }

    /// `POST /reports`. Returns what to tell the viewer.
    func send(titleId: String, episodeId: String? = nil) async -> String {
        var body = ["titleId": titleId, "reason": rawValue]
        if let episodeId { body["episodeId"] = episodeId }
        do {
            _ = try await CatalogueAPI.send("POST", "/reports", body: body, as: CatalogueAPI.Empty.self)
            return "Thanks, we'll look into it."
        } catch { return error.localizedDescription }
    }
}

extension CatalogStore {
    private struct Rated: Decodable { let review: CatalogueAPI.Review?; let summary: CatalogueAPI.Score? }

    /// [stars] 1–5, nil removes. The text of a review written on the phone is sent along, so it stays.
    func rate(_ t: Title, stars: Int?) async throws -> Title {
        var body: [String: Any]?
        if let stars {
            body = ["rating": stars]
            if let text = t.myReview?.body { body?["body"] = text }
        }
        let r = try await CatalogueAPI.send(stars == nil ? "DELETE" : "PUT", "/titles/\(t.id)/review", body: body, as: Rated.self)
        var x = t
        x.myReview = stars.map { r.review ?? CatalogueAPI.Review(rating: $0, body: t.myReview?.body) }
        x.score = r.summary ?? t.score
        return x
    }

    /// Categories, then genres: the "Browse" buttons on Home.
    func menus() async -> [(name: String, filter: [String: String])] {
        async let c = try? CatalogueAPI.get("/categories", as: [CatalogueAPI.Ref].self)
        async let g = try? CatalogueAPI.get("/genres", as: [CatalogueAPI.Ref].self)
        return (await c ?? []).map { ($0.name, ["category": $0.slug]) } + (await g ?? []).map { ($0.name, ["genre": $0.slug]) }
    }
}

// MARK: - Browse and people

private let grid = Array(repeating: GridItem(.fixed(Theme.posterSize.width), spacing: Theme.gap), count: 6)

private struct PosterGrid: View {
    let titles: [Title]
    let open: (Page) -> Void
    var onNearEnd: () -> Void = {}

    var body: some View {
        LazyVGrid(columns: grid, spacing: Theme.gap) {
            ForEach(Array(titles.enumerated()), id: \.element.id) { i, t in
                Button { open(.title(t)) } label: {
                    ArtView(title: t).frame(width: Theme.posterSize.width, height: Theme.posterSize.height)
                }
                .buttonStyle(.card)
                .onAppear { if i >= titles.count - 6 { onNearEnd() } }
            }
        }
    }
}

/// Category / genre grid (`GET /browse`).
struct BrowseView: View {
    let name: String
    let filter: [String: String]
    let open: (Page) -> Void

    private struct Grid: Decodable { let items: [CatalogueAPI.Card]; let total: Int?; let limit: Int? }
    @State private var type = ""
    @State private var sort = "newest"
    @State private var titles: [Title] = []
    @State private var page = 0
    @State private var more = true
    @State private var loading = false
    @State private var error: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 40) {
                Text(name).font(.system(size: 48, weight: .heavy)).foregroundStyle(Theme.text)
                HStack(spacing: 40) {
                    Picker("Type", selection: $type) {
                        Text("All").tag("")
                        Text("Movies").tag("movie")
                        Text("Shows").tag("series")
                    }
                    Picker("Sort", selection: $sort) {
                        Text("Newest").tag("newest")
                        Text("Release date").tag("release")
                        Text("A to Z").tag("title")
                    }
                }
                .pickerStyle(.segmented)
                PosterGrid(titles: titles, open: open) { Task { await next() } }
                if loading { ProgressView() }
                if let error {
                    Text(error).foregroundStyle(Theme.muted)
                    GoldButton(label: "Try again", systemImage: "arrow.clockwise") { Task { await next() } }
                } else if titles.isEmpty && !more {
                    Text("No titles here yet.").foregroundStyle(Theme.muted)
                }
            }
            .padding(Theme.safeX)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.bg)
        .task(id: type + sort) {
            // Coming back from a title keeps the grid.
            guard loadedFor != type + sort else { return }
            loadedFor = type + sort
            titles = []
            page = 0
            more = true
            loading = false
            await next()
        }
    }
    @State private var loadedFor: String?

    private func next() async {
        guard more, !loading else { return }
        let key = type + sort
        loading = true
        error = nil
        var q = filter
        q["sort"] = sort
        q["page"] = String(page + 1)
        q["limit"] = "30"
        if !type.isEmpty { q["type"] = type }
        do {
            let g = try await CatalogueAPI.get("/browse", q, as: Grid.self)
            guard key == type + sort else { return }
            let known = Set(titles.map(\.id))
            titles += g.items.map(CatalogueAPI.title(from:)).filter { !known.contains($0.id) }
            page += 1
            more = page * (g.limit ?? 30) < (g.total ?? 0)
        } catch let e as APIError {
            guard key == type + sort else { return }
            error = e.message
        } catch {}
        loading = false
    }
}

/// Cast & crew page (`GET /people/{id}`).
struct PersonView: View {
    let person: CatalogueAPI.PersonRef
    let open: (Page) -> Void

    private struct Detail: Decodable { let name: String?; let photoUrl: String?; let bio: String?; let titles: [CatalogueAPI.Card]? }
    @State private var detail: Detail?
    @State private var error: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 40) {
                HStack(alignment: .top, spacing: 48) {
                    if let photo = detail?.photoUrl {
                        ArtImage(path: photo).frame(width: 240, height: 240).clipShape(Circle())
                    }
                    VStack(alignment: .leading, spacing: 16) {
                        Text(detail?.name ?? person.name).font(.system(size: 56, weight: .heavy)).foregroundStyle(Theme.text)
                        if let bio = detail?.bio { Text(bio).font(.system(size: 24)).foregroundStyle(Theme.muted).lineLimit(6) }
                        if let error {
                            Text(error).foregroundStyle(Theme.muted)
                            GoldButton(label: "Try again", systemImage: "arrow.clockwise") { Task { await load() } }
                        }
                    }
                }
                PosterGrid(titles: (detail?.titles ?? []).map(CatalogueAPI.title(from:)), open: open)
            }
            .padding(Theme.safeX)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.bg)
        .task { if detail == nil { await load() } }
    }

    private func load() async {
        error = nil
        do { detail = try await CatalogueAPI.get("/people/\(person.id)", as: Detail.self) }
        catch let e as APIError { error = e.message } catch {}
    }
}

/// A row of buttons that open other pages: browse menus, cast, categories.
struct LinkRow: View {
    let title: String
    let links: [(name: String, page: Page)]
    let open: (Page) -> Void

    var body: some View {
        if !links.isEmpty {
            VStack(alignment: .leading, spacing: 16) {
                Text(title).font(.system(size: 30, weight: .bold)).foregroundStyle(Theme.text).padding(.leading, Theme.safeX)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 20) {
                        ForEach(Array(links.enumerated()), id: \.offset) { _, l in
                            Button { open(l.page) } label: { Text(l.name).font(.system(size: 26, weight: .semibold)) }
                        }
                    }
                    .padding(.horizontal, Theme.safeX)
                    .padding(.vertical, 24)
                }
                .scrollClipDisabled()
            }
        }
    }
}

// MARK: - Notifications

/// `GET /me/notifications`.
@MainActor
final class Inbox: ObservableObject {
    static let shared = Inbox()

    struct Item: Decodable, Identifiable {
        struct Link: Decodable { let type: String?; let value: String? }
        let id: String
        let title: String?
        let body: String?
        var read: Bool
        let deepLink: Link?

        private enum Keys: String, CodingKey { case id, title, body, read, deepLink }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: Keys.self)
            id = try c.decode(String.self, forKey: .id)
            title = try? c.decode(String.self, forKey: .title)
            body = try? c.decode(String.self, forKey: .body)
            read = (try? c.decode(Bool.self, forKey: .read)) ?? true
            deepLink = try? c.decode(Link.self, forKey: .deepLink)
        }
    }
    private struct Answer: Decodable { let items: [Item]; let total: Int?; let unread: Int? }

    @Published private(set) var items: [Item] = []
    @Published private(set) var unread = 0
    @Published private(set) var hasMore = false
    private var page = 0

    /// [next]: the following page, else from the top.
    func load(next: Bool = false) async throws {
        let n = next ? page + 1 : 1
        let a = try await CatalogueAPI.get("/me/notifications", ["page": String(n), "limit": "20"], as: Answer.self)
        items = next ? items + a.items : a.items
        page = n
        unread = a.unread ?? 0
        hasMore = items.count < (a.total ?? 0)
    }

    func markRead(_ item: Item) {
        guard let i = items.firstIndex(where: { $0.id == item.id }), !items[i].read else { return }
        items[i].read = true
        unread = max(0, unread - 1)
        Task { _ = try? await CatalogueAPI.send("POST", "/me/notifications/\(item.id)/read", as: CatalogueAPI.Empty.self) }
    }

    func markAllRead() async throws {
        _ = try await CatalogueAPI.send("POST", "/me/notifications/read-all", as: CatalogueAPI.Empty.self)
        for i in items.indices { items[i].read = true }
        unread = 0
    }

    func clear() {
        items = []
        unread = 0
        hasMore = false
    }
}

struct InboxView: View {
    let open: (Page) -> Void
    @ObservedObject private var inbox = Inbox.shared
    @State private var loading = true
    @State private var notice: String?

    var body: some View {
        ListPage(title: "Notifications") {
            if loading { ProgressView() } else if inbox.items.isEmpty {
                Text("Nothing new").font(.system(size: 28)).foregroundStyle(Theme.muted)
            }
            ForEach(inbox.items) { n in
                RowButton(title: n.title ?? "", note: n.body, dot: !n.read) { select(n) }
            }
            if inbox.hasMore { RowButton(title: "Show more") { run { try await inbox.load(next: true) } } }
            if inbox.unread > 0 { RowButton(title: "Mark all as read") { run { try await inbox.markAllRead() } } }
        }
        .notice($notice)
        .task {
            do { try await inbox.load() } catch let e as APIError { notice = e.message } catch {}
            loading = false
        }
    }

    private func run(_ work: @escaping @MainActor () async throws -> Void) {
        Task { do { try await work() } catch { notice = error.localizedDescription } }
    }

    private func select(_ n: Inbox.Item) {
        inbox.markRead(n)
        guard let link = n.deepLink, let value = link.value, !value.isEmpty else { return }
        guard link.type == "title" else { notice = "Open the IMAXX app on your phone to continue."; return }
        run { open(.title(CatalogueAPI.title(from: try await CatalogueAPI.get("/titles/\(value)", as: CatalogueAPI.Card.self)))) }
    }
}

// MARK: - Help

/// FAQs, how to reach support, legal pages. Writing to support happens on the phone.
struct HelpView: View {
    let open: (Page) -> Void
    @ObservedObject private var status = AppStatus.shared

    private struct Question: Decodable { let question: String; let answer: String }
    private struct Group: Decodable { let items: [Question] }
    @State private var questions: [Question] = []
    @State private var shown: Int?
    @State private var error: String?

    var body: some View {
        let c = status.config
        ListPage(title: "Help & Support", note: ((c.support?.lines ?? [])
            + ["To write to us, open the IMAXX app on your phone: My Space → Help & Support"]).joined(separator: "\n")) {
            ForEach(Array(questions.enumerated()), id: \.offset) { i, q in
                RowButton(title: q.question, note: shown == i ? q.answer : nil) { shown = shown == i ? nil : i }
            }
            if let error {
                Text(error).foregroundStyle(Theme.muted)
                RowButton(title: "Try again") { Task { await load() } }
            }
            ForEach(c.pages, id: \.slug) { p in RowButton(title: p.title) { open(.text(p)) } }
            Text("IMAXX TV \(AppStatus.version)"
                + (c.update?.available == true ? " · version \(c.update?.latestVersion ?? "") is in the App Store" : ""))
                .font(.system(size: 22)).foregroundStyle(Theme.muted)
        }
        .task { await load() }
        .task { await status.load() }
    }

    private func load() async {
        error = nil
        do { questions = try await CatalogueAPI.get("/faqs", as: [Group].self).flatMap(\.items) }
        catch let e as APIError { error = e.message } catch {}
    }
}

/// `GET /pages/{slug}` (Markdown). Each paragraph takes the focus, so the remote scrolls the text.
struct TextPageView: View {
    let page: AppStatus.PageRef

    private struct Content: Decodable { let title: String?; let body: String? }
    @State private var blocks: [String] = []
    @State private var error: String?

    var body: some View {
        ListPage(title: page.title) {
            if let error { RowButton(title: "Try again", note: error) { Task { await load() } } }
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, b in Paragraph(text: b) }
        }
        .task { await load() }
    }

    private struct Paragraph: View {
        let text: String
        @FocusState private var focused: Bool

        var body: some View {
            let heading = text.hasPrefix("#")
            let plain = heading ? text.drop { $0 == "#" }.trimmingCharacters(in: .whitespaces)
                : text.replacingOccurrences(of: #"(?m)^\s*[-*+]\s+"#, with: "• ", options: .regularExpression)
            let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
            Text((try? AttributedString(markdown: plain, options: options)) ?? AttributedString(plain))
                .font(.system(size: heading ? 34 : 26, weight: heading ? .bold : .regular))
                .foregroundStyle(heading || focused ? Theme.text : Theme.muted)
                .frame(maxWidth: 1400, alignment: .leading)
                .focusable()
                .focused($focused)
        }
    }

    private func load() async {
        error = nil
        do {
            let c = try await CatalogueAPI.get("/pages/\(page.slug)", as: Content.self)
            blocks = (c.body ?? "").replacingOccurrences(of: "\r", with: "")
                .replacingOccurrences(of: #"(?m)^(#{1,6} .*)$"#, with: "\n$1\n", options: .regularExpression)
                .components(separatedBy: "\n\n").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        } catch let e as APIError { error = e.message } catch {}
    }
}

// MARK: - List pages

struct ListPage<Content: View>: View {
    let title: String
    var note: String?
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(title).font(.system(size: 48, weight: .heavy)).foregroundStyle(Theme.text)
                if let note { Text(note).font(.system(size: 26)).foregroundStyle(Theme.muted) }
                content
            }
            .padding(Theme.safeX)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.bg)
    }
}

struct RowButton: View {
    let title: String
    var note: String?
    var value: String?
    var dot = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 18) {
                if dot { Circle().fill(Theme.gold).frame(width: 14, height: 14) }
                VStack(alignment: .leading, spacing: 6) {
                    Text(title).font(.system(size: 28, weight: .semibold))
                    if let note, !note.isEmpty { Text(note).font(.system(size: 22)).opacity(0.75) }
                }
                Spacer()
                if let value { Text(value).font(.system(size: 26, weight: .bold)) }
            }
            .multilineTextAlignment(.leading)
            .frame(width: 1200)
            .padding(.vertical, 8)
        }
    }
}
