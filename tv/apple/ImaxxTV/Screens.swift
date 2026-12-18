import AVKit
import SwiftUI

// MARK: - Home

/// Backdrop + info that follow the focused title, then the shared rails.
struct HomeView: View {
    @ObservedObject private var store = CatalogStore.shared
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
            .alert(notice ?? "", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) {}
            .task {
                // Swap in the API catalogue once it has published titles.
                await store.loadHome()
                if store.live, let first = catalog.title(catalog.hero.first ?? "") { featured = first }
            }
        }
    }

    private func play(_ t: Title) {
        Task {
            do {
                if let item = try await store.playItem(for: t) { playing = item } else { notice = "\(t.title) is coming soon to IMAXX TV" }
            } catch { notice = error.localizedDescription }
        }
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
                    GoldButton(label: title.fromApi ? "Play" : "Play Trailer", systemImage: "play.fill", action: onPlay)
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
                    if let error {
                        Text(error).font(.system(size: 22, weight: .semibold)).foregroundStyle(.red)
                    }
                    Text(t.synopsis).font(.system(size: 24)).foregroundStyle(Theme.muted).lineLimit(5)
                    Text([t.starring.isEmpty ? nil : "Starring: \(t.starring.joined(separator: ", "))",
                          t.director.map { "Director: \($0)" }].compactMap { $0 }.joined(separator: "\n"))
                        .font(.system(size: 20)).foregroundStyle(Theme.muted).lineLimit(3)
                    HStack(spacing: 24) {
                        if t.canPlay {
                            GoldButton(label: t.fromApi ? "Play" : (t.progress > 0 ? "Resume" : "Play Trailer"),
                                       systemImage: "play.fill") { play(t) }
                        }
                        // TODO(api): /me/watchlist needs the TV sign-in (code login) first.
                        GoldButton(label: added ? "In My List" : "My List", systemImage: added ? "checkmark" : "plus") {
                            added = true
                        }
                    }
                    .padding(.top, 20)
                }
                .frame(width: 900, alignment: .leading)
                .padding(.leading, Theme.safeX)
                .padding(.top, 40)
                .frame(maxWidth: .infinity, alignment: .leading)

                if !episodes.isEmpty {
                    EpisodeRail(episodes: episodes, title: t) { play(t) }.padding(.top, 80)
                }
                RailView(title: "More Like This", items: more, onOpen: onOpen)
                    .padding(.top, episodes.isEmpty ? 100 : 30)
            }
        }
        .fullScreenCover(item: $playing) { PlayerView(item: $0) }
        .alert(notice ?? "", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) {}
        .task {
            if title.fromApi {
                do {
                    let (d, eps) = try await store.detail(title)
                    detail = d
                    episodes = eps
                } catch let e as APIError {
                    self.error = e.code == "TITLE_NOT_FOUND" ? "This title isn't available." : e.message
                } catch {}
            }
            more = await store.similar(title)
        }
    }

    private func play(_ t: Title) {
        Task {
            do {
                if let item = try await store.playItem(for: t) { playing = item } else { notice = "\(t.title) is coming soon to IMAXX TV" }
            } catch { notice = error.localizedDescription }
        }
    }
}

/// Episodes of the first season: thumbnail + "1. Pilot".
struct EpisodeRail: View {
    let episodes: [CatalogueAPI.Episode]
    let title: Title
    let onPlay: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Episodes").font(.system(size: 30, weight: .bold)).foregroundStyle(Theme.text).padding(.leading, Theme.safeX)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: Theme.gap) {
                    ForEach(episodes) { e in
                        Button(action: onPlay) {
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

/// Native tvOS player: Siri Remote / any remote play-pause, scrubbing and Menu/Back work out of the box.
/// Plays the API's signed HLS links (AVPlayer) or bundled files.
/// TODO(video): FairPlay DRM for the main video (docs/platform-parity.md §4).
struct PlayerView: UIViewControllerRepresentable {
    let item: PlayItem

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let vc = AVPlayerViewController()
        let playerItem = AVPlayerItem(url: item.url)
        let meta = AVMutableMetadataItem()
        meta.identifier = .commonIdentifierTitle
        meta.value = item.label as NSString
        playerItem.externalMetadata = [meta]
        vc.player = AVPlayer(playerItem: playerItem)
        vc.player?.play()
        return vc
    }

    func updateUIViewController(_ vc: AVPlayerViewController, context: Context) {}

    static func dismantleUIViewController(_ vc: AVPlayerViewController, coordinator: ()) {
        vc.player?.pause()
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

/// Bundled list until the API has titles. TODO(api): /me/watchlist, /me/continue-watching
/// and /me/history need the TV sign-in (code login) + a profile.
struct MyListView: View {
    @ObservedObject private var store = CatalogStore.shared
    @State private var path: [Title] = []

    var body: some View {
        let all = store.catalog.all
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 30) {
                    if store.live {
                        Text("Sign in to see your list and continue watching.")
                            .font(.system(size: 28)).foregroundStyle(Theme.muted).padding(.leading, Theme.safeX)
                    } else {
                    RailView(title: "Continue Watching", items: all.filter { $0.progress > 0 }, style: "continue") {
                        path.append($0)
                    }
                    RailView(title: "My List", items: all.filter { $0.original }) { path.append($0) }
                    }
                }
                .padding(.vertical, 40)
            }
            .navigationDestination(for: Title.self) { DetailsView(title: $0) { path.append($0) } }
        }
    }
}

// MARK: - Account / TV sign-in

/// TV half of "sign in with your phone". TODO(api): POST /auth/tv/code and poll
/// until the phone approves it via POST /auth/tv/approve.
struct SignInView: View {
    @State private var code = String((0..<6).map { _ in "ABCDEFGHJKLMNPQRSTUVWXYZ23456789".randomElement()! })

    var body: some View {
        HStack(spacing: 80) {
            VStack(alignment: .leading, spacing: 20) {
                Text("Sign in with your phone").font(.system(size: 56, weight: .heavy))
                Text("1.  Open the IMAXX app on your phone").font(.system(size: 30, weight: .bold))
                Text("2.  Go to Account → Sign in on TV").font(.system(size: 30, weight: .bold))
                Text("3.  Enter this code").font(.system(size: 30, weight: .bold))
                HStack(spacing: 16) {
                    ForEach(Array(code.enumerated()), id: \.offset) { _, ch in
                        Text(String(ch))
                            .font(.system(size: 64, weight: .heavy))
                            .foregroundStyle(Theme.gold)
                            .frame(width: 96, height: 120)
                            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16))
                            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.gold, lineWidth: 3))
                    }
                }
                .padding(.top, 20)
                Text("Placeholder code — waiting for the TV sign-in API.")
                    .font(.system(size: 20)).foregroundStyle(Theme.muted).padding(.top, 20)
            }
            if let logo = Media.image("brand/logo.png") {
                Image(uiImage: logo).resizable().scaledToFit().frame(width: 420)
            }
        }
        .foregroundStyle(Theme.text)
        .padding(Theme.safeX)
        .focusable()  // lets the tab bar hand focus down here
    }
}
