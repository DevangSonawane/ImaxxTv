import SwiftUI

// MARK: - Account tab

struct AccountView: View {
    @ObservedObject private var session = TVSession.shared

    @ObservedObject private var inbox = Inbox.shared
    @AppStorage(PlaySettings.autoplayKey) private var autoplay = true
    @State private var path: [Page] = []

    var body: some View {
        NavigationStack(path: $path) {
            account.navigationDestination(for: Page.self) { PageView(page: $0) { path.append($0) } }
        }
    }

    @ViewBuilder private var account: some View {
        if session.isSignedIn {
            VStack(alignment: .leading, spacing: 24) {
                Text("Account").font(.system(size: 40, weight: .heavy))
                Text("Signed in as \(session.user?.name ?? session.user?.email ?? session.user?.phone ?? "you")")
                    .font(.system(size: 30, weight: .bold))
                if let p = session.profile {
                    Text("Watching as \(p.name)").font(.system(size: 24)).foregroundStyle(Theme.muted)
                }
                if let plan = session.plan { PlanCard(plan: plan) { path.append(.plans) } }
                HStack(spacing: 24) {
                    GoldButton(label: "Switch profile", systemImage: "person.2.fill") { session.switchProfile() }
                    if session.profile != nil {
                        GoldButton(label: inbox.unread > 0 ? "Notifications (\(inbox.unread))" : "Notifications", systemImage: "bell") {
                            path.append(.inbox)
                        }
                    }
                    GoldButton(label: "Help", systemImage: "questionmark.circle") { path.append(.help) }
                    GoldButton(label: "Sign out", systemImage: "rectangle.portrait.and.arrow.right") {
                        Task { await session.signOut() }
                    }
                }
                .padding(.top, 20)
                GoldButton(label: "Autoplay next episode: \(autoplay ? "On" : "Off")", systemImage: "forward.end") { autoplay.toggle() }
                Spacer()
            }
            .foregroundStyle(Theme.text)
            .padding(Theme.safeX)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .task { _ = try? await session.loadPlan() }
            .task { if session.profile != nil { try? await inbox.load() } }
        } else {
            SignInView { path.append(.help) }
        }
    }
}

/// "Sign in with your phone": shows the device code and waits for the phone to approve it.
/// The QR code shows once the backend's `verificationUrlComplete` is public.
struct SignInView: View {
    var onHelp: () -> Void = {}
    @ObservedObject private var session = TVSession.shared
    @State private var code: TVSession.DeviceCode?
    @State private var error: String?
    @State private var attempt = 0

    var body: some View {
        HStack(spacing: 80) {
            VStack(alignment: .leading, spacing: 20) {
                Text("Sign in with your phone").font(.system(size: 56, weight: .heavy))
                if let reason = session.expiredReason {
                    Text(reason).font(.system(size: 24, weight: .semibold)).foregroundStyle(.red)
                }
                Text("1.  Open the IMAXX app on your phone\(code?.publicUrl.map { ", or go to \($0)" } ?? "")")
                    .font(.system(size: 30, weight: .bold))
                Text("2.  Go to My Space → Sign in on TV").font(.system(size: 30, weight: .bold))
                Text("3.  Enter this code").font(.system(size: 30, weight: .bold))
                Group {
                    if let error {
                        Text(error).font(.system(size: 24, weight: .semibold)).foregroundStyle(.red)
                    } else if let code {
                        HStack(spacing: 14) {
                            ForEach(Array(code.userCode.enumerated()), id: \.offset) { _, ch in
                                if ch == "-" {
                                    Text("–").font(.system(size: 64, weight: .heavy)).foregroundStyle(Theme.gold)
                                } else {
                                    Text(String(ch))
                                        .font(.system(size: 64, weight: .heavy))
                                        .foregroundStyle(Theme.gold)
                                        .frame(width: 88, height: 112)
                                        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16))
                                        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.gold, lineWidth: 3))
                                }
                            }
                        }
                    } else {
                        ProgressView()
                    }
                }
                .frame(height: 130, alignment: .leading)
                .padding(.top, 20)
                HStack(spacing: 24) {
                    GoldButton(label: error == nil ? "Get a new code" : "Try again", systemImage: "arrow.clockwise") { attempt += 1 }
                    GoldButton(label: "Help", systemImage: "questionmark.circle", action: onHelp)
                }
            }
            QRCode(url: code?.qrUrl, caption: "Scan to sign in")
        }
        .foregroundStyle(Theme.text)
        .padding(Theme.safeX)
        .task(id: attempt) { await run() }
    }

    /// Stops by itself when the tab closes (the task is cancelled); an expired code is replaced.
    private func run() async {
        code = nil
        error = nil
        do {
            while !Task.isCancelled {
                let c = try await TVSession.shared.startCode()
                code = c
                if try await TVSession.shared.waitForApproval(of: c) { return }
            }
        } catch let e as APIError {
            error = e.message
        } catch {}
    }
}

// MARK: - Who's watching

/// Profiles are created and edited on the phone.
struct ProfilesView: View {
    @ObservedObject private var session = TVSession.shared
    @State private var error: String?
    @State private var locked: TVSession.Profile?

    private static let colors = [
        ("#F2C14E", "#C08A1E"), ("#3D7BF7", "#1C4FC2"), ("#E5484D", "#A61F2A"), ("#30A46C", "#18794E"),
        ("#8E4EC6", "#5B2A8C"), ("#F76B15", "#BD4B07"), ("#12A594", "#0D6F64"), ("#D6409F", "#9E1F70"),
        ("#8D8D93", "#55555B"), ("#5EB1EF", "#2B7BBF"), ("#A18072", "#6E5246"), ("#BDEE63", "#7DA62F"),
    ]

    var body: some View {
        VStack(spacing: 60) {
            Text("Who's watching?").font(.system(size: 64, weight: .heavy))
            HStack(alignment: .top, spacing: 40) {
                ForEach(session.profiles) { p in
                    VStack(spacing: 24) {
                        Button { open(p) } label: {
                            ZStack {
                                let n = Int((p.avatar ?? "").filter(\.isNumber)) ?? 1
                                let c = Self.colors[max(0, n - 1) % Self.colors.count]
                                LinearGradient(colors: [Color(hex: c.0), Color(hex: c.1)], startPoint: .topLeading, endPoint: .bottomTrailing)
                                Text(p.isKids == true ? "KIDS" : String(p.name.prefix(1)).uppercased())
                                    .font(.system(size: 72, weight: .heavy)).foregroundStyle(.white)
                            }
                            .frame(width: 220, height: 220)
                        }
                        .buttonStyle(.card)
                        Label(p.name, systemImage: p.requiresPin == true ? "lock.fill" : "")
                            .labelStyle(ProfileLabel(showIcon: p.requiresPin == true))
                    }
                }
            }
            if let error {
                Text(error).font(.system(size: 24, weight: .semibold)).foregroundStyle(.red)
                if session.profiles.isEmpty {
                    GoldButton(label: "Try again", systemImage: "arrow.clockwise") { Task { await load() } }
                }
            } else if session.profiles.isEmpty {
                ProgressView()
            }
        }
        .foregroundStyle(Theme.text)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.bg)
        .task { await load() }
        .fullScreenCover(item: $locked) { p in PinView(profile: p) { select(p) } }
    }

    private struct ProfileLabel: LabelStyle {
        let showIcon: Bool
        func makeBody(configuration: Configuration) -> some View {
            HStack(spacing: 8) {
                if showIcon { configuration.icon.foregroundStyle(Theme.muted) }
                configuration.title
            }
            .font(.system(size: 24, weight: .semibold))
        }
    }

    private func load() async {
        error = nil
        do { try await session.loadProfiles() } catch { self.error = error.localizedDescription }
    }

    private func open(_ p: TVSession.Profile) {
        if p.requiresPin == true { locked = p } else { select(p) }
    }

    private func select(_ p: TVSession.Profile) {
        Task {
            do { try await session.select(p) } catch let e as APIError where e.code == "PROFILE_LOCKED" {
                locked = p
            } catch { self.error = error.localizedDescription }
        }
    }
}

/// Remote-friendly PIN pad. Menu/Back cancels.
struct PinView: View {
    let profile: TVSession.Profile
    let onUnlocked: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var pin = ""
    @State private var error = ""
    @State private var busy = false

    var body: some View {
        VStack(spacing: 28) {
            Text("Enter the PIN for \(profile.name)").font(.system(size: 40, weight: .heavy))
            HStack(spacing: 28) {
                ForEach(0..<4, id: \.self) { i in
                    Circle().fill(i < pin.count ? Theme.gold : .clear)
                        .overlay(Circle().stroke(Theme.gold, lineWidth: 3)).frame(width: 28, height: 28)
                }
            }
            Text(error).font(.system(size: 24, weight: .semibold)).foregroundStyle(.red).frame(height: 36)
            ForEach([["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"], ["", "0", "⌫"]], id: \.self) { row in
                HStack(spacing: 24) {
                    ForEach(row, id: \.self) { k in
                        if k.isEmpty { Color.clear.frame(width: 160, height: 80) } else {
                            Button { tap(k) } label: {
                                Text(k).font(.system(size: 36, weight: .bold)).frame(width: 100, height: 50)
                            }
                            .frame(width: 160, height: 80)
                        }
                    }
                }
            }
        }
        .foregroundStyle(Theme.text)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.bg)
    }

    private func tap(_ k: String) {
        guard !busy else { return }
        error = ""
        if k == "⌫" { pin = String(pin.dropLast()); return }
        pin += k
        guard pin.count == 4 else { return }
        busy = true
        Task {
            do {
                try await TVSession.shared.unlock(profile, pin: pin)
                dismiss()
                onUnlocked()
            } catch let e as APIError {
                let left = e.attemptsLeft.map { " Tries left: \($0)" } ?? ""
                error = e.code == "PIN_INVALID" ? "Wrong PIN.\(left)" : e.message
                pin = ""
            } catch { pin = "" }
            busy = false
        }
    }
}
