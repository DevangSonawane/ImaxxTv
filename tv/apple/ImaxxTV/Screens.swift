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
        TVSession.shared.paywall = Paywall(titleId: title.id, title: title.title, error: e) {
            Task { await openPlayer(get, title: title, playing: playing, notice: notice) }
        }
    } catch let e as APIError where e.code == "SCREEN_LIMIT_REACHED" {
        TVSession.shared.screenLimit = ScreenLimit(devices: e.devices ?? []) {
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
    @State private var path: [Page] = []
    @State private var menus: [(name: String, filter: [String: String])] = []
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
                        HeroInfo(title: featured, onPlay: { play(featured) }, onMore: { path.append(.title(featured)) })
                            .frame(height: 520, alignment: .bottomLeading)
                        ForEach(catalog.rails) { rail in
                            RailView(
                                title: rail.title, items: catalog.items(rail), style: rail.style,
                                subtitle: rail.subtitle, focused: $focusedCard, onOpen: { path.append(.title($0)) })
                        }
                        LinkRow(title: "Browse", links: menus.map { ($0.name, .browse($0.name, $0.filter)) }) { path.append($0) }
                    }
                    .padding(.bottom, 80)
                }
            }
            .onChange(of: focusedCard) { _, key in
                if let id = key?.split(separator: "|").first, let t = catalog.title(String(id)) {
                    withAnimation(.easeOut(duration: 0.3)) { featured = t }
                }
            }
            .navigationDestination(for: Page.self) { PageView(page: $0) { path.append($0) } }
            .fullScreenCover(item: $playing) { PlayerView(item: $0) }
            .notice($notice)
            .task(id: "\(session.profile?.id ?? "")-\(store.watched)") {
                // Swap in the API catalogue once it has published titles; reload per profile and after watching.
                await store.loadHome()
                if store.live, let first = catalog.title(catalog.hero.first ?? "") { featured = first }
                if store.live, menus.isEmpty { menus = await store.menus() }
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
    /// Opens another page (pushes onto the caller's NavigationStack).
    var open: (Page) -> Void = { _ in }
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
    @State private var rating = false
    @State private var reporting = false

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
                    Text(([t.score?.label].compactMap { $0 } + t.genres).joined(separator: " · ")).font(.system(size: 20)).foregroundStyle(Theme.muted)
                    if t.comingSoon == true {
                        Text("Coming soon").font(.system(size: 22, weight: .semibold)).foregroundStyle(Theme.gold)
                    }
                    if let error {
                        Text(error).font(.system(size: 22, weight: .semibold)).foregroundStyle(.red)
                    }
                    Text(t.synopsis).font(.system(size: 24)).foregroundStyle(Theme.muted).lineLimit(5)
                        .frame(maxWidth: 900, alignment: .leading)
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
                        if t.fromApi {
                            GoldButton(label: t.myReview.map { "Rated \($0.rating)/5" } ?? "Rate",
                                       systemImage: t.myReview == nil ? "star" : "star.fill") { signedIn { rating = true } }
                            GoldButton(label: "Report", systemImage: "flag") { signedIn { reporting = true } }
                        }
                    }
                    .padding(.top, 20)
                }
                .frame(width: 1500, alignment: .leading)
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
                LinkRow(title: "Cast & crew", links: (t.people ?? []).prefix(12).map { ($0.name, .person($0)) }, open: open)
                    .padding(.top, 40)
                LinkRow(title: "Categories", links: (t.categories ?? []).map { ($0.name, .browse($0.name, ["category": $0.slug])) }, open: open)
                RailView(title: "More Like This", items: more) { open(.title($0)) }
                    .padding(.top, episodes.isEmpty ? 100 : 30)
            }
        }
        .fullScreenCover(item: $playing) { PlayerView(item: $0) }
        .notice($notice)
        .confirmationDialog("Rate \(t.title)", isPresented: $rating, titleVisibility: .visible) {
            ForEach((1...5).reversed(), id: \.self) { n in
                Button(String(repeating: "★", count: n) + String(repeating: "☆", count: 5 - n)) { rate(t, n) }
            }
            if t.myReview != nil { Button("Remove my rating", role: .destructive) { rate(t, nil) } }
        } message: { Text("To write a review, use the IMAXX app on your phone.") }
        .confirmationDialog("Report a problem", isPresented: $reporting, titleVisibility: .visible) {
            ForEach(ReportReason.allCases) { r in
                Button(r.label) { Task { notice = await r.send(titleId: t.id) } }
            }
        }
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

    /// Rating and reporting need a profile.
    private func signedIn(_ then: () -> Void) {
        if session.profile != nil { then() } else { session.tab = .account }
    }

    private func rate(_ t: Title, _ stars: Int?) {
        Task {
            do { detail = try await store.rate(t, stars: stars) } catch { notice = error.localizedDescription }
        }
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
/// playback session alive, gets a new link when the signed one expired, offers "Skip intro" and
/// "Next episode" (contextual actions) and has "Report a problem" in the transport bar. No DRM at launch.
struct PlayerView: UIViewControllerRepresentable {
    let item: PlayItem

    func makeCoordinator() -> Coordinator { Coordinator(item) }

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let vc = AVPlayerViewController()
        vc.player = context.coordinator.player
        context.coordinator.controller = vc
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
        weak var controller: AVPlayerViewController?
        private var clock: Any?
        private var ended: NSObjectProtocol?
        private var offer = ""
        private var busy = false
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
            clock = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 1, preferredTimescale: 1), queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.showOffer() }
            }
        }

        /// As often as the server asks. `410 SESSION_ENDED`: play again from the same second.
        private func startBeat() {
            beat?.invalidate()
            guard item.sessionId != nil else { return }
            beat = Timer.scheduledTimer(withTimeInterval: item.beat, repeats: true) { [weak self] _ in
                Task { @MainActor in
                    guard let self, !self.closed, !self.busy else { return }
                    let old = self.item
                    if await CatalogStore.shared.heartbeat(old) { return }
                    guard self.item.id == old.id else { return }
                    self.item.sessionId = nil
                    await self.replay()
                }
            }
        }

        // MARK: Skip intro, next episode, report

        /// "Skip intro" between the intro markers; "Next" in the credits, or in the last 20 s without a marker.
        private func showOffer() {
            guard !closed, let p = position, p.of.isFinite, p.of > 0 else { return }
            let m = item.markers
            var show = ""
            if let end = m?.introEndSeconds, p.at >= m?.introStartSeconds ?? 0, p.at < end - 1 { show = "intro" }
            else if item.next != nil {
                let credits = m?.creditsStartSeconds ?? 0
                if credits > 0 ? p.at >= credits : p.of > 120 && p.of - p.at <= 20 { show = "next" }
            }
            guard show != offer else { return }
            offer = show
            switch show {
            case "intro":
                controller?.contextualActions = [UIAction(title: "Skip intro", image: UIImage(systemName: "forward.end")) { [weak self] _ in self?.skipIntro() }]
            case "next":
                controller?.contextualActions = [UIAction(title: "Next: \(item.next?.label ?? "")", image: UIImage(systemName: "forward.end.fill")) { [weak self] _ in self?.playNext() }]
            default: controller?.contextualActions = []
            }
        }

        private func skipIntro() {
            guard let end = item.markers?.introEndSeconds else { return }
            player.seek(to: CMTime(seconds: end, preferredTimescale: 600))
        }

        private func playNext() {
            guard let t = item.title, let next = item.next, !busy, !closed else { return }
            busy = true
            save()
            player.pause()
            let old = item
            Task {
                await CatalogStore.shared.endSession(old)
                await open(t, next, at: nil)
                busy = false
            }
        }

        private func fillMenu() {
            guard let t = item.title else { return }
            var menu = [UIAction(title: "Report a problem", image: UIImage(systemName: "flag")) { [weak self] _ in self?.report(t) }]
            if item.next != nil {
                menu.insert(UIAction(title: "Next episode", image: UIImage(systemName: "forward.end")) { [weak self] _ in self?.playNext() }, at: 0)
            }
            controller?.transportBarCustomMenuItems = menu
        }

        private func report(_ t: Title) {
            player.pause()
            let episode = item.episode?.id
            ask("Report a problem", item.label, ReportReason.allCases.map { r in
                (r.label, { [weak self] in self?.send(r, t.id, episode) })
            })
        }

        private func send(_ r: ReportReason, _ titleId: String, _ episodeId: String?) {
            Task {
                let answer = await r.send(titleId: titleId, episodeId: episodeId)
                ask(answer, nil, [])
            }
        }

        private func stop(_ d: ActiveDevice, then again: @escaping @MainActor () -> Void) {
            Task {
                do {
                    try await d.stop()
                    again()
                } catch { ask(error.localizedDescription, nil, []) }
            }
        }

        private func ask(_ title: String, _ message: String?, _ choices: [(String, @MainActor () -> Void)]) {
            guard !closed, let controller else { return }
            let a = UIAlertController(title: title, message: message, preferredStyle: .alert)
            for (label, run) in choices { a.addAction(UIAlertAction(title: label, style: .default) { _ in run() }) }
            a.addAction(UIAlertAction(title: choices.isEmpty ? "OK" : "Cancel", style: .cancel))
            controller.present(a, animated: true)
        }

        /// Asks for a link and plays it; what the API refuses is shown over the player.
        private func open(_ t: Title, _ episode: PlayEpisode?, at: Double?) async {
            do {
                guard let next = try await CatalogStore.shared.playItem(for: t, episode: episode) else { return }
                if closed { await CatalogStore.shared.endSession(next); return }
                start(next, at: at ?? Double(next.startAt))
            } catch let e as APIError {
                let again: @MainActor () -> Void = { [weak self] in Task { await self?.open(t, episode, at: at) } }
                if e.code == "SCREEN_LIMIT_REACHED", let devices = e.devices, !devices.isEmpty {
                    ask("Too many screens", "Your plan's screens are all in use. Stop one to watch here.", devices.map { d in
                        ("Stop \(d.name)", { [weak self] in
                            self?.stop(d, then: again)
                        })
                    })
                } else if e.status == 402 {
                    ask(e.message, "Leave the player and press Play on the title to subscribe, rent or buy.", [("Try again", again)])
                } else { ask(e.message, nil, [("Try again", again)]) }
            } catch {}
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
            if let ended { NotificationCenter.default.removeObserver(ended) }
            ended = NotificationCenter.default.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: playerItem, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { if PlaySettings.autoplay { self?.playNext() } }
            }
            player.replaceCurrentItem(with: playerItem)
            if item.title != nil {
                offer = ""
                controller?.contextualActions = []
                fillMenu()
                startBeat()
            }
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
            guard Date.now.timeIntervalSince(reloadedAt) > 60 else {
                if item.title != nil { ask("This video could not be played.", nil, [("Try again", { [weak self] in Task { await self?.replay() } })]) }
                return
            }
            await replay()
        }

        private func replay() async {
            guard !closed, !busy, let t = item.title else { return }
            busy = true
            reloadedAt = .now
            let at = player.currentTime().seconds
            await CatalogStore.shared.endSession(item)
            await open(t, item.episode, at: at.isFinite && at > 0 ? at : nil)
            busy = false
        }

        func close() {
            let last = position, item = item
            closed = true
            beat?.invalidate()
            rateObserver = nil
            statusObserver = nil
            if let timeObserver { player.removeTimeObserver(timeObserver) }
            if let clock { player.removeTimeObserver(clock) }
            if let ended { NotificationCenter.default.removeObserver(ended) }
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
    @State private var path: [Page] = []
    @State private var results: [Title] = CatalogStore.shared.catalog.all
    @State private var message: String?

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(Theme.posterSize.width), spacing: Theme.gap), count: 6),
                          spacing: Theme.gap) {
                    ForEach(results) { t in
                        Button { path.append(.title(t)) } label: {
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
            .navigationDestination(for: Page.self) { PageView(page: $0) { path.append($0) } }
        }
    }
}

// MARK: - My Space

/// Continue watching, my list and history of the profile (`/me/…`); bundled rows until the API has titles.
struct MyListView: View {
    @ObservedObject private var store = CatalogStore.shared
    @ObservedObject private var session = TVSession.shared
    @State private var path: [Page] = []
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
                    RailView(title: "Continue Watching", items: resume, style: "continue") { path.append(.title($0)) }
                    RailView(title: "My List", items: list) { path.append(.title($0)) }
                    RailView(title: "Watch History", items: store.live ? mine?.history ?? [] : []) { path.append(.title($0)) }
                }
                .padding(.vertical, 40)
            }
            .navigationDestination(for: Page.self) { PageView(page: $0) { path.append($0) } }
            .onAppear { Task { await load() } }
        }
    }

    private func load() async {
        mine = store.live && session.profile != nil ? await store.mySpace() : nil
    }
}
