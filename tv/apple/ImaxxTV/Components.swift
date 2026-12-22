import SwiftUI

/// Key art with the title's palette gradient behind it as a fallback.
struct ArtView: View {
    let title: Title
    var portrait = true
    var showTitle = true

    var body: some View {
        let path = portrait ? (title.portraitArt ?? title.landscapeArt) : (title.landscapeArt ?? title.portraitArt)
        let needsTitle = showTitle && !(portrait && title.posterHasTitle && title.portraitArt != nil)
        ZStack(alignment: .bottomLeading) {
            LinearGradient(
                colors: [Color(hex: title.palette.a), Color(hex: title.palette.b)],
                startPoint: .topLeading, endPoint: .bottomTrailing)
            ArtImage(path: path)
            if needsTitle {
                LinearGradient(colors: [.clear, .black.opacity(0.8)], startPoint: .center, endPoint: .bottom)
                Text(title.title)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Theme.text)
                    .lineLimit(2)
                    .padding(14)
            }
            if !portrait && title.progress > 0 {
                GeometryReader { g in
                    VStack {
                        Spacer()
                        ZStack(alignment: .leading) {
                            Rectangle().fill(.white.opacity(0.24))
                            Rectangle().fill(Theme.gold).frame(width: g.size.width * title.progress)
                        }
                        .frame(height: 6)
                    }
                }
            }
        }
        .clipped()
    }
}

/// A titled horizontal row of focusable cards. Uses the native tvOS card
/// button style (lift + parallax on focus) so it feels at home on Apple TV.
struct RailView: View {
    let title: String
    let items: [Title]
    var style = "poster"
    var subtitle: String?
    var focused: FocusState<String?>.Binding? = nil
    let onOpen: (Title) -> Void

    private var size: CGSize {
        switch style {
        case "large": return Theme.largeSize
        case "wide", "continue": return Theme.wideSize
        default: return Theme.posterSize
        }
    }

    var body: some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 16) {
                Text(title)
                    .font(.system(size: 30, weight: .bold))
                    .foregroundStyle(Theme.text)
                    .padding(.leading, Theme.safeX)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle).font(.system(size: 22)).foregroundStyle(Theme.muted).padding(.leading, Theme.safeX)
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .bottom, spacing: Theme.gap) {
                        ForEach(Array(items.enumerated()), id: \.offset) { i, t in
                            HStack(alignment: .bottom, spacing: 4) {
                                if style == "top10" {
                                    Text("\(t.rank ?? i + 1)")
                                        .font(.system(size: 160, weight: .black))
                                        .foregroundStyle(Theme.dim)
                                }
                                card(t, key: "\(self.title)#\(i)")
                            }
                        }
                    }
                    .padding(.horizontal, Theme.safeX)
                    .padding(.vertical, 30)
                }
                .scrollClipDisabled()
            }
        }
    }

    @ViewBuilder
    private func card(_ t: Title, key: String) -> some View {
        let button = Button { onOpen(t) } label: {
            ArtView(title: t, portrait: !(style == "wide" || style == "continue"))
                .frame(width: size.width, height: size.height)
        }
        .buttonStyle(.card)
        if let focused {
            button.focused(focused, equals: "\(t.id)|\(key)")
        } else {
            button
        }
    }
}

struct GoldButton: View {
    let label: String
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(label, systemImage: systemImage)
                .font(.system(size: 26, weight: .bold))
                .padding(.horizontal, 12)
        }
    }
}

/// A bundled image, or an API image URL (AsyncImage) — nothing while it loads.
struct ArtImage: View {
    let path: String?

    var body: some View {
        if Media.isRemote(path), let url = URL(string: path!) {
            AsyncImage(url: url) { phase in
                if let image = phase.image { image.resizable().scaledToFill() } else { Color.clear }
            }
        } else if let img = Media.image(path) {
            Image(uiImage: img).resizable().scaledToFill()
        }
    }
}

extension View {
    /// A short message with an OK button.
    func notice(_ text: Binding<String?>) -> some View {
        alert(text.wrappedValue ?? "", isPresented: Binding(get: { text.wrappedValue != nil }, set: { if !$0 { text.wrappedValue = nil } })) {}
    }
}
