import AVKit
import SwiftUI

/// Play for every screen: signed out → Account tab; `402` → the paywall, then plays
/// again once something was bought; anything else the API refuses → its message.
@MainActor
func openPlayer(
    _ get: @escaping @MainActor () async throws -> PlayItem?, title: Title, playing: Binding<PlayItem?>, notice: Binding<String?>
) async {
    do {
        if let item = try await get() { playing.wrappedValue = item } else { notice.wrappedValue = "\(title.title) is coming soon to IMAXX TV" }
    } catch let e as APIError where e.code == "SIGN_IN_REQUIRED" {
        if TVSession.shared.isSignedIn { TVSession.shared.switchProfile() } else { TVSession.shared.tab = .account }
    } catch let e as APIError where e.status == 402 {
        TVSession.shared.paywall = Paywall(title: title.title, error: e) {
            Task { await openPlayer(get, title: title, playing: playing, notice: notice) }
        }
    } catch { notice.wrappedValue = error.localizedDescription }
}

// MARK: - Home

/// Backdrop + info that follow the focused title, then the shared rails.
struct HomeView: View {
    @ObservedObject private var store = CatalogStore.shared
    @ObservedObject private var session = TVSession.shared
    @State private var featured: Title
    @State private var playing: PlayItem?
    @State private var notice: String?
    @State private var path: [Title] = []
    @FocusState private var focusedCard: String?

    init() {
        let c = CatalogStore.shared.catalog
        _featured = State(initialValue: c.title(c.hero.first ?? "") ?? c.all[0])
    }

    private var catalog: Catalog { store.catalog }

    var body: some View {
        NavigationStack(path: $path) {
            ZStack(alignment: .topLeading) {
                Backdrop(title: featured)
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 30) {
                        HeroInfo(title: featured, onPlay: { play(featured) }, onMore: { path.append(featured) })
                            .frame(height: 520, alignment: .bottomLeading)
                        ForEach(catalog.rails) { rail in
                            RailView(
                                title: rail.title, items: catalog.items(rail), style: rail.style,
                                focused: $focusedCard, onOpen: { path.append($0) })
                        }
                    }
                    .padding(.bottom, 80)
                }
            }
            .onChange(of: focusedCard) { _, key in
                if let id = key?.split(separator: "|").first, let t = catalog.title(String(id)) {
                    withAnimation(.easeOut(duration: 0.3)) { featured = t }
                }
            }
            .navigationDestination(for: Title.self) { DetailsView(title: $0) { path.append($0) } }
            .fullScreenCover(item: $playing) { PlayerView(item: $0) }
            .notice($notice)
            .task(id: "\(session.profile?.id ?? "")-\(store.watched)") {
                // Swap in the API catalogue once it has published titles; reload per profile and after watching.
                await store.loadHome()
                if store.live, let first = catalog.title(catalog.hero.first ?? "") { featured = first }
            }
        }
    }

    private func play(_ t: Title) {
        Task { await openPlayer({ try await store.playItem(for: t) }, title: t, playing: $playing, notice: $notice) }
    }
}

struct Backdrop: View {
    let title: Title
    var body: some View {
        ZStack {
            Theme.bg
            HStack {
                Spacer()
                ArtImage(path: title.bannerArt ?? title.landscapeArt)
                    .frame(width: 1380, height: 810).clipped()
                    .id(title.id)
                    .transition(.opacity)
            }
            .frame(maxHeight: .infinity, alignment: .top)
            LinearGradient(
                stops: [.init(color: Theme.bg, location: 0.3), .init(color: Theme.bg.opacity(0.9), location: 0.5),
                        .init(color: Theme.bg.opacity(0), location: 0.8)],
                startPoint: .leading, endPoint: .trailing)
            LinearGradient(
                stops: [.init(color: Theme.bg.opacity(0), location: 0.45), .init(color: Theme.bg, location: 0.78)],
                startPoint: .top, endPoint: .bottom)
        }
        .ignoresSafeArea()
    }
}

struct HeroInfo: View {
    let title: Title
    let onPlay: () -> Void
    let onMore: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Spacer()
            if title.original {
                Text("IMAXX ORIGINAL").font(.system(size: 20, weight: .semibold)).tracking(4).foregroundStyle(Theme.gold)
            }
            Text(title.title).font(.system(size: 64, weight: .heavy)).foregroundStyle(Theme.text).lineLimit(2)
            Text(title.metaLine).font(.system(size: 24, weight: .semibold)).foregroundStyle(Theme.muted)
            Text(title.synopsis).font(.system(size: 24)).foregroundStyle(Theme.muted).lineLimit(3)
            HStack(spacing: 24) {
                if title.canPlay {
                    GoldButton(label: title.fromApi ? title.playLabel : "Play Trailer", systemImage: "play.fill", action: onPlay)
                }
                GoldButton(label: "More Info", systemImage: "info.circle", action: onMore)
            }
            .padding(.top, 16)
        }
        .frame(width: 860, alignment: .leading)
        .padding(.leading, Theme.safeX)
    }
}

// MARK: - Details

struct DetailsView: View {
    let title: Title
    /// Opens another title (pushes onto the caller's NavigationStack).
    var onOpen: (Title) -> Void = { _ in }
    @ObservedObject private var store = CatalogStore.shared
    @State private var detail: Title?
    @ObservedObject private var session = TVSession.shared
    @State private var seasons: [CatalogueAPI.Season] = []
    @State private var season = 1
    @State private var episodes: [CatalogueAPI.Episode] = []
    @State private var more: [Title] = []
    @State private var error: String?
    @State private var playing: PlayItem?
    @State private var notice: String?
    @State private var added = false

    var body: some View {
        let t = detail ?? title
        ZStack(alignment: .topLeading) {
            Backdrop(title: t)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if t.original {
                        Text("IMAXX ORIGINAL").font(.system(size: 20, weight: .semibold)).tracking(4).foregroundStyle(Theme.gold)
                    }
                    Text(t.title).font(.system(size: 64, weight: .heavy)).foregroundStyle(Theme.text)
                    Text([t.year > 0 ? String(t.year) : "", t.rating, t.duration, t.language].filter { !$0.isEmpty }
                        .joined(separator: "   "))
                        .font(.system(size: 24, weight: .semibold)).foregroundStyle(Theme.muted)
                    Text(t.genres.joined(separator: " · ")).font(.system(size: 20)).foregroundStyle(Theme.muted)
                    if t.comingSoon == true {
                        Text("Coming soon").font(.system(size: 22, weight: .semibold)).foregroundStyle(Theme.gold)
                    }
                    if let error {
                        Text(error).font(.system(size: 22, weight: .semibold)).foregroundStyle(.red)
                    }
                    Text(t.synopsis).font(.system(size: 24)).foregroundStyle(Theme.muted).lineLimit(5)
                    Text([t.starring.isEmpty ? nil : "Starring: \(t.starring.joined(separator: ", "))",
                          t.director.map { "Director: \($0)" }].compactMap { $0 }.joined(separator: "\n"))
                        .font(.system(size: 20)).foregroundStyle(Theme.muted).lineLimit(3)
                    HStack(spacing: 24) {
                        if t.canPlay {
                            GoldButton(label: t.playLabel, systemImage: "play.fill") { play(t) }
                        }
                        if t.fromApi, t.hasTrailer == true {
                            GoldButton(label: "Trailer", systemImage: "film") { playTrailer(t) }
                        }
                        GoldButton(label: added ? "In My List" : "My List", systemImage: added ? "checkmark" : "plus") {
                            toggleList(t)
                        }
                    }
                    .padding(.top, 20)
                }
                .frame(width: 900, alignment: .leading)
                .padding(.leading, Theme.safeX)
                .padding(.top, 40)
                .frame(maxWidth: .infinity, alignment: .leading)

                if seasons.count > 1 {
                    HStack(spacing: 20) {
                        ForEach(seasons, id: \.seasonNumber) { s in
                            GoldButton(label: "Season \(s.seasonNumber)", systemImage: s.seasonNumber == season ? "checkmark" : "list.bullet") {
                                Task { await loadSeason(s.seasonNumber) }
                            }
                        }
                    }
                    .padding(.leading, Theme.safeX).padding(.top, 60).frame(maxWidth: .infinity, alignment: .leading)
                }
                if !episodes.isEmpty {
                    EpisodeRail(episodes: episodes, title: t) { e in
                        play(t, PlayEpisode(id: e.id, label: "S\(season) E\(e.episodeNumber)"))
                    }
                    .padding(.top, seasons.count > 1 ? 20 : 80)
                }
                RailView(title: "More Like This", items: more, onOpen: onOpen)
                    .padding(.top, episodes.isEmpty ? 100 : 30)
            }
        }
        .fullScreenCover(item: $playing) { PlayerView(item: $0) }
        .notice($notice)
        .task(id: store.watched) { await load() }
        .task {
            more = await store.similar(title)
        }
    }

    private func play(_ t: Title, _ episode: PlayEpisode? = nil) {
        Task { await openPlayer({ try await store.playItem(for: t, episode: episode) }, title: t, playing: $playing, notice: $notice) }
    }

    private func playTrailer(_ t: Title) {
        Task { await openPlayer({ try await store.trailerItem(for: t) }, title: t, playing: $playing, notice: $notice) }
    }

    private func toggleList(_ t: Title) {
        guard t.fromApi else { added.toggle(); return }
        guard session.profile != nil else { session.tab = .account; return }
        Task {
            do { added = try await store.setInList(t, !added) } catch { notice = error.localizedDescription }
        }
    }

    private func load() async {
        guard title.fromApi else { return }
        do {
            let (d, all) = try await store.detail(title)
            detail = d
            seasons = all
            added = d.inList ?? false
            error = nil
            if let n = d.resume?.seasonNumber ?? all.first?.seasonNumber { await loadSeason(n) }
        } catch let e as APIError {
            error = e.code == "TITLE_NOT_FOUND" ? "This title isn't available." : e.message
        } catch {}
    }

    private func loadSeason(_ n: Int) async {
        season = n
        let list = (try? await store.episodes(title, season: n)) ?? []
        if season == n { episodes = list }
    }
}

/// Episodes of one season: thumbnail + "1. Pilot".
struct EpisodeRail: View {
    let episodes: [CatalogueAPI.Episode]
    let title: Title
    let onPlay: (CatalogueAPI.Episode) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Episodes").font(.system(size: 30, weight: .bold)).foregroundStyle(Theme.text).padding(.leading, Theme.safeX)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: Theme.gap) {
                    ForEach(episodes) { e in
                        Button { onPlay(e) } label: {
                            ZStack(alignment: .bottomLeading) {
                                LinearGradient(colors: [Color(hex: title.palette.a), Color(hex: title.palette.b)],
                                               startPoint: .topLeading, endPoint: .bottomTrailing)
                                ArtImage(path: e.thumbnailUrl ?? title.landscapeArt)
                                LinearGradient(colors: [.clear, .black.opacity(0.8)], startPoint: .center, endPoint: .bottom)
                                Text("\(e.episodeNumber). \(e.title)\(e.isFree == true ? "  · FREE" : "")")
                                    .font(.system(size: 22, weight: .semibold)).foregroundStyle(Theme.text).padding(14)
                            }
                            .frame(width: Theme.wideSize.width, height: Theme.wideSize.height)
                            .clipped()
                        }
                        .buttonStyle(.card)
                    }
                }
                .padding(.horizontal, Theme.safeX)
                .padding(.vertical, 30)
            }
            .scrollClipDisabled()
        }
    }
}

// MARK: - Player

/// Native tvOS player: remote play-pause, scrubbing, Menu/Back and the audio / subtitle menus
/// (from the HLS manifest) work out of the box. The coordinator reports progress, keeps the
/// playback session alive and gets a new link when the signed one expired. No DRM at launch.
struct PlayerView: UIViewControllerRepresentable {
    let item: PlayItem

    func makeCoordinator() -> Coordinator { Coordinator(item) }

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let vc = AVPlayerViewController()
        vc.player = context.coordinator.player
        context.coordinator.start(context.coordinator.item, at: Double(item.startAt))
        return vc
    }

    func updateUIViewController(_ vc: AVPlayerViewController, context: Context) {}

    static func dismantleUIViewController(_ vc: AVPlayerViewController, coordinator: Coordinator) {
        coordinator.close()
    }

    @MainActor
    final class Coordinator {
        let player = AVPlayer()
        private(set) var item: PlayItem
        private var timeObserver: Any?
        private var statusObserver: NSKeyValueObservation?
        private var rateObserver: NSKeyValueObservation?
        private var beat: Timer?
        private var reloadedAt = Date.distantPast
        private var closed = false

        init(_ item: PlayItem) {
            self.item = item
            guard item.title != nil else { return }
            timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 15, preferredTimescale: 1), queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.save() }
            }
            rateObserver = player.observe(\.timeControlStatus) { [weak self] p, _ in
                guard p.timeControlStatus == .paused else { return }
                Task { @MainActor in self?.save() }
            }
            beat = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
                Task { @MainActor in
                    guard let self, !self.closed else { return }
                    await CatalogStore.shared.heartbeat(self.item)
                }
            }
        }

        func start(_ item: PlayItem, at seconds: Double) {
            self.item = item
            let playerItem = AVPlayerItem(url: item.url)
            let meta = AVMutableMetadataItem()
            meta.identifier = .commonIdentifierTitle
            meta.value = item.label as NSString
            playerItem.externalMetadata = [meta]
            statusObserver = playerItem.observe(\.status) { [weak self] i, _ in
                guard i.status == .failed else { return }
                Task { @MainActor in await self?.reload() }
            }
            player.replaceCurrentItem(with: playerItem)
            if seconds > 0 { player.seek(to: CMTime(seconds: seconds, preferredTimescale: 600)) }
            player.play()
        }

        private var position: (at: Double, of: Double)? {
            guard let i = player.currentItem, i.status == .readyToPlay else { return nil }
            return (player.currentTime().seconds, i.duration.seconds)
        }

        private func save() {
            guard !closed, let p = position else { return }
            let item = item
            Task { await CatalogStore.shared.saveProgress(item, position: p.at, duration: p.of) }
        }

        /// Signed links expire (`403 STREAM_LINK_EXPIRED`): one new link, at most once a minute.
        private func reload() async {
            guard !closed, let t = item.title, Date.now.timeIntervalSince(reloadedAt) > 60 else { return }
            reloadedAt = .now
            let old = item
            let at = player.currentTime().seconds
            await CatalogStore.shared.endSession(old)
            guard let next = try? await CatalogStore.shared.playItem(for: t, episode: old.episode) else { return }
            if closed { await CatalogStore.shared.endSession(next); return }
            start(next, at: at.isFinite && at > 0 ? at : Double(next.startAt))
        }

        func close() {
            let last = position, item = item
            closed = true
            beat?.invalidate()
            rateObserver = nil
            statusObserver = nil
            if let timeObserver { player.removeTimeObserver(timeObserver) }
            player.pause()
            player.replaceCurrentItem(with: nil)
            guard item.title != nil else { return }
            Task {
                if let last { await CatalogStore.shared.saveProgress(item, position: last.at, duration: last.of) }
                await CatalogStore.shared.endSession(item)
                CatalogStore.shared.didWatch()
            }
        }
    }
}

// MARK: - Search

struct SearchView: View {
    @ObservedObject private var store = CatalogStore.shared
    @State private var query = ""
    @State private var path: [Title] = []
    @State private var results: [Title] = CatalogStore.shared.catalog.all
    @State private var message: String?

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(Theme.posterSize.width), spacing: Theme.gap), count: 6),
                          spacing: Theme.gap) {
                    ForEach(results) { t in
                        Button { path.append(t) } label: {
                            ArtView(title: t).frame(width: Theme.posterSize.width, height: Theme.posterSize.height)
                        }
                        .buttonStyle(.card)
                    }
                }
                .padding(Theme.safeX)
                if let message {
                    Text(message).font(.system(size: 24)).foregroundStyle(Theme.muted)
                }
            }
            // Native tvOS search keyboard (also supports Siri dictation and the iPhone keyboard).
            .searchable(text: $query, prompt: "Titles, genres, cast")
            .task(id: query) {
                // GET /search after a pause in typing (bundled titles until the API has some).
                if store.live { try? await Task.sleep(for: .milliseconds(400)) }
                guard !Task.isCancelled else { return }
                do {
                    results = try await store.search(query)
                    message = results.isEmpty && !query.isEmpty ? "No titles match \"\(query)\"." : nil
                } catch let e as APIError {
                    message = e.code == "RATE_LIMITED" ? "Too many searches. Try again soon." : e.message
                } catch {}
            }
            .navigationDestination(for: Title.self) { DetailsView(title: $0) { path.append($0) } }
        }
    }
}

// MARK: - My Space

/// Continue watching, my list and history of the profile (`/me/…`); bundled rows until the API has titles.
struct MyListView: View {
    @ObservedObject private var store = CatalogStore.shared
    @ObservedObject private var session = TVSession.shared
    @State private var path: [Title] = []
    @State private var mine: CatalogStore.MySpace?

    private var message: String? {
        guard store.live else { return nil }
        guard session.profile != nil else { return "Sign in on the Account tab to see your list and continue watching." }
        guard let mine else { return nil }
        return mine.resume.isEmpty && mine.list.isEmpty && mine.history.isEmpty
            ? "Titles you save or start watching show up here." : nil
    }

    var body: some View {
        let all = store.catalog.all
        let resume = store.live ? mine?.resume ?? [] : all.filter { $0.progress > 0 }
        let list = store.live ? mine?.list ?? [] : all.filter { $0.original }
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 30) {
                    if let message {
                        Text(message).font(.system(size: 28)).foregroundStyle(Theme.muted).padding(.leading, Theme.safeX)
                    }
                    RailView(title: "Continue Watching", items: resume, style: "continue") { path.append($0) }
                    RailView(title: "My List", items: list) { path.append($0) }
                    RailView(title: "Watch History", items: store.live ? mine?.history ?? [] : []) { path.append($0) }
                }
                .padding(.vertical, 40)
            }
            .navigationDestination(for: Title.self) { DetailsView(title: $0) { path.append($0) } }
            .onAppear { Task { await load() } }
        }
    }

    private func load() async {
        mine = store.live && session.profile != nil ? await store.mySpace() : nil
    }
}
