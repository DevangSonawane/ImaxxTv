import CoreImage.CIFilterBuiltins
import SwiftUI

// Plans on Apple TV (PAYMENTS_API_v2.md): the phone or the website pays. This app shows the
// plan, explains a 402 ("Scan to subscribe"), notices the purchase and plays.

// MARK: - Entitlements

/// `GET /me/entitlements`: what the account can watch, wherever it was bought.
struct Entitlements: Decodable, Equatable {
    struct Plan: Decodable, Equatable { let id: String?; let name: String? }
    struct Subscription: Decodable, Equatable {
        let plan: Plan?
        let endsAt: String?
        let source: String?
        let autoRenew: Bool?
        /// `admin` plans are given by support: no change or cancel.
        var isSelfServe: Bool { source == "razorpay" || source == "trial" }
    }
    struct Upcoming: Decodable, Equatable { let plan: Plan?; let startsAt: String? }
    struct Owned: Decodable, Equatable {
        struct Card: Decodable, Equatable { let id: String? }
        let title: Card?
        let expiresAt: String?
    }
    let subscription: Subscription?
    let upcoming: Upcoming?
    let rentals: [Owned]?
    let purchases: [Owned]?

    /// Changes when anything was bought, changed, extended or ended.
    var fingerprint: String {
        let titles = ((rentals ?? []) + (purchases ?? [])).map { "\($0.title?.id ?? "") \($0.expiresAt ?? "")" }
        return ([subscription?.plan?.id, subscription?.endsAt, upcoming?.plan?.id].map { $0 ?? "" } + titles).joined(separator: "|")
    }

    static func load() async throws -> Entitlements {
        try await CatalogueAPI.get("/me/entitlements", as: Entitlements.self)
    }

    /// "2027-01-20T…Z" → "20 Jan 2027".
    static func day(_ iso: String) -> String? {
        let f = ISO8601DateFormatter()
        var d = f.date(from: iso)
        if d == nil {
            f.formatOptions.insert(.withFractionalSeconds)
            d = f.date(from: iso)
        }
        guard let d else { return nil }
        let out = DateFormatter()
        out.locale = Locale(identifier: "en_IN")
        out.dateFormat = "d MMM yyyy"
        return out.string(from: d)
    }
}

/// `details.options` of `402 PAYMENT_REQUIRED`.
struct PaywallOptions: Decodable {
    struct Rent: Decodable { let price: Double?; let windowHours: Int? }
    struct Buy: Decodable { let price: Double? }
    var subscription: Bool?
    var rent: Rent?
    var buy: Buy?

    /// "Subscribe, rent for ₹49 (48 h) or buy for ₹149"; empty when the API gave none.
    var sentence: String {
        var ways: [String] = []
        if subscription == true { ways.append("subscribe") }
        if let p = rent?.price { ways.append("rent for \(Self.rupees(p))\(rent?.windowHours.map { " (\($0) h)" } ?? "")") }
        if let p = buy?.price { ways.append("buy for \(Self.rupees(p))") }
        guard let last = ways.last else { return "" }
        let text = ways.count == 1 ? last : "\(ways.dropLast().joined(separator: ", ")) or \(last)"
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    static func rupees(_ n: Double) -> String {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "en_IN")
        f.numberStyle = .decimal
        f.minimumFractionDigits = n == n.rounded() ? 0 : 2
        f.maximumFractionDigits = 2
        return "₹\(f.string(from: NSNumber(value: n)) ?? "\(n)")"
    }
}

/// An open paywall: what was refused, and how to play it again.
struct Paywall: Identifiable {
    let id = UUID()
    let title: String
    let error: APIError
    let retry: @MainActor () -> Void
}

// MARK: - Paywall

/// "Scan to subscribe". Asks for the entitlements every 10 s; when something new is there it
/// closes and the title plays. Menu/Back closes it.
struct PaywallView: View {
    let paywall: Paywall
    @ObservedObject private var session = TVSession.shared
    @State private var link: String?
    @State private var known: String?
    @State private var note = ""

    var body: some View {
        let options = paywall.error.options ?? PaywallOptions()
        let what = options.sentence
        let subscribe = options.subscription == true || what.isEmpty
        let verb = subscribe ? "subscribe" : "watch"
        HStack(spacing: 80) {
            VStack(alignment: .leading, spacing: 22) {
                Text(link == nil ? "Use your phone to \(verb)" : "Scan to \(verb)").font(.system(size: 56, weight: .heavy))
                Text(what.isEmpty ? paywall.error.message : "\(what) to watch \(paywall.title).")
                    .font(.system(size: 28)).foregroundStyle(Theme.muted).lineLimit(2)
                Group {
                    Text(link == nil ? "1.  Open the IMAXX app on your phone" : "1.  Scan the code, or open the IMAXX app on your phone")
                    Text(subscribe ? "2.  Go to My Space → Subscription and choose a plan" : "2.  Find \(paywall.title) and press Play")
                    Text("3.  It starts here by itself")
                }
                .font(.system(size: 30, weight: .bold))
                Text((session.user?.email ?? session.user?.phone ?? session.user?.name).map { "Use the same account: \($0)" }
                    ?? "Use the account this TV is signed in with.")
                    .font(.system(size: 24)).foregroundStyle(Theme.muted)
                HStack(spacing: 24) {
                    GoldButton(label: "I've paid, check now", systemImage: "arrow.clockwise") { Task { await check(asked: true) } }
                    GoldButton(label: "Not now", systemImage: "xmark") { session.paywall = nil }
                }
                .padding(.top, 20)
                Text(note).font(.system(size: 24)).foregroundStyle(Theme.muted).frame(height: 36)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            QRCode(url: link, caption: "Scan to \(verb)")
        }
        .foregroundStyle(Theme.text)
        .padding(Theme.safeX)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.bg)
        .task {
            known = session.plan?.fingerprint
            while !Task.isCancelled {
                await check()
                try? await Task.sleep(for: .seconds(10))
            }
        }
        .task {
            // The QR code carries a sign-in code that runs out. It isn't polled: this TV is signed in.
            while !Task.isCancelled, let c = try? await session.startCode() {
                link = c.qrUrl
                guard link != nil else { return }
                try? await Task.sleep(for: .seconds(c.expiresIn ?? 600))
            }
        }
    }

    private func check(asked: Bool = false) async {
        do {
            let now = try await session.loadPlan().fingerprint
            if let known, known != now {
                guard session.paywall?.id == paywall.id else { return }
                session.unlocked = paywall
                session.paywall = nil
                return
            }
            known = now
            if asked { note = "Nothing new yet. It can take a minute after paying." }
        } catch {
            if asked { note = error.localizedDescription }
        }
    }
}

/// The activate page as a QR code, or the logo until the backend has a public one.
struct QRCode: View {
    let url: String?
    let caption: String

    var body: some View {
        if let url, let image = Self.image(url) {
            VStack(spacing: 20) {
                Image(uiImage: image).interpolation(.none).resizable().scaledToFit()
                    .padding(24).frame(width: 400, height: 400)
                    .background(.white, in: RoundedRectangle(cornerRadius: 16))
                    .accessibilityLabel(caption)
                Text(caption).font(.system(size: 24)).foregroundStyle(Theme.muted)
            }
        } else if let logo = Media.image("brand/logo.png") {
            Image(uiImage: logo).resizable().scaledToFit().frame(width: 360)
        }
    }

    private static func image(_ text: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        guard let out = filter.outputImage, let cg = CIContext().createCGImage(out, from: out.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

// MARK: - Account tab

/// The account's plan. It is changed and cancelled on the phone.
struct PlanCard: View {
    let plan: Entitlements

    var body: some View {
        let sub = plan.subscription
        VStack(alignment: .leading, spacing: 10) {
            Text(sub.map { "\($0.plan?.name ?? "") plan" } ?? "No active plan").font(.system(size: 30, weight: .bold))
            if let sub, let day = sub.endsAt.flatMap(Entitlements.day) {
                Text("\(sub.autoRenew == true ? "Renews on" : "Watch until") \(day)").foregroundStyle(Theme.muted)
            }
            if let next = plan.upcoming, let name = next.plan?.name {
                Text(next.startsAt.flatMap(Entitlements.day).map { "\(name) starts on \($0)" } ?? "\(name) starts next")
                    .foregroundStyle(Theme.gold)
            }
            Text(sub?.isSelfServe == false
                ? "This plan was given by support. Contact support to change it."
                : "\(sub == nil ? "Subscribe" : "Change or cancel it") in the IMAXX app on your phone: My Space → Subscription")
                .foregroundStyle(Theme.muted)
        }
        .font(.system(size: 24))
        .padding(32)
        .frame(width: 1000, alignment: .leading)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16))
    }
}
