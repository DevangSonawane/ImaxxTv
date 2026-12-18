import AVKit
import SwiftUI

// MARK: - Home

/// Backdrop + info that follow the focused title, then the shared rails.
struct HomeView: View {
    let catalog = Catalog.shared
    @State private var featured: Title
    @State private var playing: Title?
    @State private var path: [Title] = []
    @FocusState private var focusedCard: String?

    init() {
        let c = Catalog.shared
        _featured = State(initialValue: c.title(c.hero.first ?? "") ?? c.all[0])
    }

    var body: some View {
        NavigationStack(path: $path) {
            ZStack(alignment: .topLeading) {
                Backdrop(title: featured)
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 30) {
                        HeroInfo(title: featured, onPlay: { playing = featured }, onMore: { path.append(featured) })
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
            .fullScreenCover(item: $playing) { PlayerView(title: $0) }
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
                if let img = Media.image(title.landscapeArt) {
                    Image(uiImage: img).resizable().scaledToFill()
                        .frame(width: 1380, height: 810).clipped()
                        .id(title.id)
                        .transition(.opacity)
                }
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
                if title.trailer != nil { GoldButton(label: "Play Trailer", systemImage: "play.fill", action: onPlay) }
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
    @State private var playing: Title?
    @State private var added = false

    var body: some View {
        let c = Catalog.shared
        let similar = c.all.filter { $0.id != title.id && !Set($0.genres).isDisjoint(with: title.genres) }
        let more = similar.isEmpty ? c.all.filter { $0.id != title.id } : similar
        ZStack(alignment: .topLeading) {
            Backdrop(title: title)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if title.original {
                        Text("IMAXX ORIGINAL").font(.system(size: 20, weight: .semibold)).tracking(4).foregroundStyle(Theme.gold)
                    }
                    Text(title.title).font(.system(size: 64, weight: .heavy)).foregroundStyle(Theme.text)
                    Text([String(title.year), title.rating, title.duration, title.language].joined(separator: "   "))
                        .font(.system(size: 24, weight: .semibold)).foregroundStyle(Theme.muted)
                    Text(title.genres.joined(separator: " · ")).font(.system(size: 20)).foregroundStyle(Theme.muted)
                    Text(title.synopsis).font(.system(size: 24)).foregroundStyle(Theme.muted).lineLimit(5)
                    Text("Starring: \(title.starring.joined(separator: ", "))" + (title.director.map { "\nDirector: \($0)" } ?? ""))
                        .font(.system(size: 20)).foregroundStyle(Theme.muted).lineLimit(3)
                    HStack(spacing: 24) {
                        if title.trailer != nil {
                            GoldButton(label: title.progress > 0 ? "Resume" : "Play Trailer", systemImage: "play.fill") {
                                playing = title
                            }
                        }
                        // TODO(api): save to the profile's list.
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

                RailView(title: "More Like This", items: more, onOpen: onOpen)
                    .padding(.top, 100)
            }
        }
        .fullScreenCover(item: $playing) { PlayerView(title: $0) }
    }
}

// MARK: - Player

/// Native tvOS player: Siri Remote / any remote play-pause, scrubbing and Menu/Back work out of the box.
/// TODO(video): switch to HLS + FairPlay DRM (docs/platform-parity.md §4).
struct PlayerView: UIViewControllerRepresentable {
    let title: Title

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let vc = AVPlayerViewController()
        if let url = title.trailerURL {
            let item = AVPlayerItem(url: url)
            let meta = AVMutableMetadataItem()
            meta.identifier = .commonIdentifierTitle
            meta.value = title.title as NSString
            item.externalMetadata = [meta]
            vc.player = AVPlayer(playerItem: item)
            vc.player?.play()
        }
        return vc
    }

    func updateUIViewController(_ vc: AVPlayerViewController, context: Context) {}

    static func dismantleUIViewController(_ vc: AVPlayerViewController, coordinator: ()) {
        vc.player?.pause()
    }
}

// MARK: - Search

struct SearchView: View {
    @State private var query = ""
    @State private var path: [Title] = []

    private var results: [Title] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        let all = Catalog.shared.all
        guard !q.isEmpty else { return all }
        return all.filter {
            $0.title.lowercased().contains(q) || $0.genres.contains { $0.lowercased().contains(q) }
                || $0.starring.contains { $0.lowercased().contains(q) }
        }
    }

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
            }
            // Native tvOS search keyboard (also supports Siri dictation and the iPhone keyboard).
            .searchable(text: $query, prompt: "Titles, genres, cast")
            .navigationDestination(for: Title.self) { DetailsView(title: $0) { path.append($0) } }
        }
    }
}

// MARK: - My Space

/// TODO(api): profile list + watch history from the backend.
struct MyListView: View {
    @State private var path: [Title] = []

    var body: some View {
        let all = Catalog.shared.all
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 30) {
                    RailView(title: "Continue Watching", items: all.filter { $0.progress > 0 }, style: "continue") {
                        path.append($0)
                    }
                    RailView(title: "My List", items: all.filter { $0.original }) { path.append($0) }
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
