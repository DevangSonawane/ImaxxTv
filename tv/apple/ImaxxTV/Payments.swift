import CoreImage.CIFilterBuiltins
import SwiftUI

// Plans on Apple TV (PAYMENTS_API_v2.md, TV_QR_PAYMENTS_API.md): the phone pays. This app shows
// the plan and the plans on offer, a code to pay with on the phone, and plays once it is paid.

// MARK: - Entitlements

/// `GET /me/entitlements`: what the account can watch, wherever it was bought.
struct Entitlements: Decodable, Equatable {
    struct Plan: Decodable, Equatable {
        let id: String?
        let name: String?
        var period: String?
        var price: Double?
        var maxQuality: String?
        var maxScreens: Int?
        var hasAds: Bool?
        var features: [String]?

        /// "₹199 / month"
        var priceLine: String {
            let unit = ["quarterly": "3 months", "yearly": "year"][period ?? ""] ?? "month"
            return "\(PaywallOptions.rupees(price ?? 0)) / \(unit)"
        }
        var about: String {
            var parts: [String] = []
            if let maxQuality { parts.append("Up to \(maxQuality) video") }
            if let maxScreens { parts.append("\(maxScreens) \(maxScreens == 1 ? "screen" : "screens") at a time") }
            parts.append(hasAds == true ? "With ads" : "No ads")
            return (parts + (features ?? [])).joined(separator: " · ")
        }
    }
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
    let titleId: String
    let title: String
    let error: APIError
    let retry: @MainActor () -> Void
}

// MARK: - Paying on the phone

/// What the phone is asked to pay for: the body of `POST /checkout/qr`.
struct PayOrder: Hashable {
    let kind: String
    var titleId: String?
    /// Without it the plan is chosen on the phone.
    var planId: String?

    var body: [String: Any] {
        var b: [String: Any] = ["kind": kind]
        if let titleId { b["titleId"] = titleId }
        if let planId { b["planId"] = planId }
        return b
    }

    /// Picking [plan] (nil: choose on the phone) on this account: the order, or why there is nothing to buy.
    static func plan(_ plan: Entitlements.Plan?, on account: Entitlements?) -> (order: PayOrder?, note: String?) {
        guard let sub = account?.subscription else { return (PayOrder(kind: "subscription", planId: plan?.id), nil) }
        guard sub.isSelfServe else { return (nil, "Your plan was given by support. Contact support to change it.") }
        let waiting = account?.upcoming != nil
        if let plan, plan.id == sub.plan?.id {
            if sub.autoRenew == true || waiting { return (nil, "You're already on this plan.") }
            return (PayOrder(kind: "subscription", planId: plan.id), nil)
        }
        return waiting ? (nil, "A plan change is already scheduled.") : (PayOrder(kind: "change", planId: plan?.id), nil)
    }
}

/// `POST /checkout/qr`.
struct PayCode: Decodable {
    struct Item: Decodable {
        struct Card: Decodable { let title: String?; let price: Double?; let rentHours: Int? }
        let kind: String?
        let plan: Entitlements.Plan?
        let title: Card?

        /// "Rent Demo Film for ₹49 · 48 hours", "Premium plan · ₹199 / month"
        var line: String {
            let name = title?.title ?? "this title"
            let cost = title?.price.map { " for \(PaywallOptions.rupees($0))" } ?? ""
            switch kind {
            case "rent": return "Rent \(name)\(cost)\(title?.rentHours.map { " · \($0) hours" } ?? "")"
            case "buy": return "Buy \(name)\(cost)"
            case "change": return plan.map { "Change to \($0.name ?? "") · \($0.priceLine)" } ?? "Choose your new plan on your phone"
            default: return plan.map { "\($0.name ?? "") plan · \($0.priceLine)" } ?? "Choose a plan on your phone"
            }
        }
    }
    let code: String
    let payUrl: String?
    let payUrlComplete: String?
    let expiresIn: Int?
    let interval: Int?
    let item: Item?

    /// For the QR code; nil while the backend still points the page at localhost.
    var qrUrl: String? { TVSession.DeviceCode.ifPublic(payUrlComplete) }
    /// "imaxxtv.in/pay"
    var page: String? {
        TVSession.DeviceCode.ifPublic(payUrl)?.replacingOccurrences(of: "^https?://(www\\.)?", with: "", options: .regularExpression)
    }

    static func cancel(_ code: String) async {
        _ = try? await CatalogueAPI.send("DELETE", "/checkout/qr/\(code)", as: CatalogueAPI.Empty.self)
    }
}

/// Gets a code, polls it until the phone has paid, and replaces it before it runs out.
@MainActor
final class QrCheckout: ObservableObject {
    private struct Poll: Decodable { let status: String }

    @Published private(set) var code: PayCode?
    @Published private(set) var status = "pending"
    @Published private(set) var error: String?
    /// An unscanned code this close to its end is replaced.
    private static let renewBefore: TimeInterval = 30

    /// True once paid; false when it gave up with [error]. Cancelling the task cancels the code.
    func run(_ order: PayOrder) async -> Bool {
        error = nil
        code = nil
        status = "pending"
        var until = Date()
        defer {
            // Left without paying. A new task: this one is cancelled.
            if status != "paid", let left = code?.code { Task { await PayCode.cancel(left) } }
        }
        while !Task.isCancelled {
            if code == nil || (status == "pending" && until.timeIntervalSinceNow < Self.renewBefore) {
                do {
                    // Its own task, so that leaving meanwhile can't lose the code it creates.
                    let new = try await Task {
                        try await CatalogueAPI.send("POST", "/checkout/qr", body: order.body, as: PayCode.self)
                    }.value
                    if let old = code?.code { Task { await PayCode.cancel(old) } }
                    code = new
                    until = Date().addingTimeInterval(TimeInterval(new.expiresIn ?? 900))
                } catch {
                    // The code on screen still works.
                    if code == nil { self.error = error.localizedDescription; return false }
                }
            }
            guard let now = code else { return false }
            guard (try? await Task.sleep(for: .seconds(now.interval ?? 3))) != nil else { return false }
            do {
                status = try await CatalogueAPI.get("/checkout/qr/\(now.code)", as: Poll.self).status
            } catch let e as APIError where e.code == "PAY_CODE_INVALID" {
                status = "expired"
            } catch let e as APIError where e.status != 0 && e.status != 429 && e.status < 500 {
                error = e.message
                return false
            } catch {} // offline or throttled: keep waiting
            if status == "expired" {
                code = nil
                status = "pending"
            }
            if status == "paid" {
                _ = try? await TVSession.shared.loadPlan()
                return true
            }
        }
        return false
    }
}

/// "Pay on your phone": the code and its QR code. An Apple TV never opens Razorpay.
struct PayView: View {
    let order: PayOrder
    /// True once paid, false on Cancel or Menu/Back.
    let done: (Bool) -> Void
    @ObservedObject private var session = TVSession.shared
    @StateObject private var pay = QrCheckout()
    @State private var attempt = 0

    private var statusLine: String {
        switch pay.status {
        case "opened": return "Continue on your phone…"
        case "paying": return "Waiting for payment…"
        case "paid": return "Payment received ✔"
        default: return "Scan with your phone to pay"
        }
    }

    var body: some View {
        let paid = pay.status == "paid"
        HStack(spacing: 80) {
            VStack(alignment: .leading, spacing: 24) {
                Text("Pay on your phone").font(.system(size: 56, weight: .heavy))
                if let item = pay.code?.item {
                    Text(item.line).font(.system(size: 30, weight: .bold)).foregroundStyle(Theme.gold).lineLimit(2)
                }
                if let error = pay.error {
                    Text(error).font(.system(size: 28, weight: .semibold)).foregroundStyle(.red)
                } else if let code = pay.code {
                    Text(code.page.map { "Scan the QR code, or open \($0) and enter this code" }
                        ?? "In the IMAXX app on your phone, go to My Space → Pay for a TV and enter this code")
                        .font(.system(size: 30, weight: .bold))
                    Text(code.code).font(.system(size: 96, weight: .heavy)).foregroundStyle(Theme.gold)
                    Text(statusLine).font(.system(size: 30, weight: .bold)).foregroundStyle(paid ? Theme.gold : Theme.text)
                } else {
                    ProgressView()
                }
                Text((session.user?.email ?? session.user?.phone ?? session.user?.name).map { "Paying for \($0)" }
                    ?? "The payment is for the account this TV is signed in with.")
                    .font(.system(size: 24)).foregroundStyle(Theme.muted)
                HStack(spacing: 24) {
                    if pay.error != nil {
                        GoldButton(label: "Try again", systemImage: "arrow.clockwise") { attempt += 1 }
                    }
                    GoldButton(label: paid ? "Continue" : "Cancel", systemImage: paid ? "checkmark" : "xmark") { done(paid) }
                }
                .padding(.top, 20)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            QRCode(url: paid ? nil : pay.code?.qrUrl, caption: "Scan to pay")
        }
        .foregroundStyle(Theme.text)
        .padding(Theme.safeX)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.bg)
        .onExitCommand { done(paid) }
        .task(id: attempt) {
            guard await pay.run(order) else { return }
            // Long enough to read "Payment received".
            guard (try? await Task.sleep(for: .seconds(2))) != nil else { return }
            done(true)
        }
    }
}

// MARK: - Plans

/// Every plan, or "choose on my phone". Picking one opens [PayView].
struct PlansView: View {
    @ObservedObject private var session = TVSession.shared
    @Environment(\.dismiss) private var dismiss
    @State private var plans: [Entitlements.Plan]?
    @State private var error: String?
    @State private var note: String?
    @State private var order: PayOrder?

    var body: some View {
        let mine = session.plan?.subscription?.plan?.id
        if let order {
            PayView(order: order) { paid in
                self.order = nil
                if paid { dismiss() }
            }
        } else {
            ListPage(title: session.plan?.subscription == nil ? "Choose a plan" : "Change plan",
                     note: "You pay on your phone. One plan works on every device. Prices include GST.") {
                if let plans {
                    RowButton(title: "Choose on my phone", note: "Compare plans and enter a coupon there") { pick(nil) }
                    ForEach(Array(plans.enumerated()), id: \.offset) { _, p in
                        RowButton(title: p.name ?? "", note: p.about,
                                  value: (p.id == mine ? "Your plan · " : "") + p.priceLine, dot: p.id == mine) { pick(p) }
                    }
                } else if let error {
                    Text(error).font(.system(size: 24)).foregroundStyle(Theme.muted)
                    RowButton(title: "Try again") { Task { await load() } }
                } else {
                    ProgressView()
                }
            }
            .task { await load() }
            .notice($note)
        }
    }

    private func pick(_ plan: Entitlements.Plan?) {
        let (order, note) = PayOrder.plan(plan, on: session.plan)
        self.order = order
        self.note = note
    }

    /// The account's plan must be known too: it decides between buying and changing.
    private func load() async {
        error = nil
        do {
            try await session.loadPlan()
            plans = try await CatalogueAPI.get("/plans", as: [Entitlements.Plan].self)
        } catch is CancellationError {} catch { self.error = error.localizedDescription }
    }
}

// MARK: - Paywall

/// Subscribe, rent or buy, each paid on the phone. Then it closes and the title plays; the same
/// when something was bought on another device meanwhile. Menu/Back closes it.
struct PaywallView: View {
    let paywall: Paywall
    @ObservedObject private var session = TVSession.shared
    @State private var known: String?
    @State private var order: PayOrder?
    @State private var note: String?

    var body: some View {
        Group {
            if let order {
                PayView(order: order) { paid in
                    if paid { unlock() } else { self.order = nil }
                }
            } else {
                options.task { await watch() }
            }
        }
        .notice($note)
    }

    private var options: some View {
        let ways = paywall.error.options ?? PaywallOptions()
        let what = ways.sentence
        return VStack(alignment: .leading, spacing: 22) {
            Text("Watch \(paywall.title)").font(.system(size: 56, weight: .heavy))
            Text(what.isEmpty ? paywall.error.message : "\(what) to watch \(paywall.title).").lineLimit(2)
            Text("You pay on your phone, and it starts here by itself.")
            HStack(spacing: 24) {
                if ways.subscription == true || what.isEmpty {
                    GoldButton(label: "Subscribe", systemImage: "star") {
                        let (order, note) = PayOrder.plan(nil, on: session.plan)
                        self.order = order
                        self.note = note
                    }
                }
                if let price = ways.rent?.price {
                    GoldButton(label: "Rent for \(PaywallOptions.rupees(price))\(ways.rent?.windowHours.map { " · \($0) h" } ?? "")",
                               systemImage: "clock") { order = PayOrder(kind: "rent", titleId: paywall.titleId) }
                }
                if let price = ways.buy?.price {
                    GoldButton(label: "Buy for \(PaywallOptions.rupees(price))", systemImage: "cart") {
                        order = PayOrder(kind: "buy", titleId: paywall.titleId)
                    }
                }
                GoldButton(label: "Not now", systemImage: "xmark") { session.paywall = nil }
            }
            .foregroundStyle(Theme.text)
            .padding(.top, 20)
        }
        .font(.system(size: 28))
        .foregroundStyle(Theme.muted)
        .padding(Theme.safeX)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(Theme.bg)
    }

    /// Bought in the phone app or on another TV? Asks for the entitlements every 10 s.
    private func watch() async {
        if known == nil { known = session.plan?.fingerprint }
        while !Task.isCancelled {
            if let now = try? await session.loadPlan().fingerprint {
                if let known, known != now { return unlock() }
                known = now
            }
            try? await Task.sleep(for: .seconds(10))
        }
    }

    private func unlock() {
        guard session.paywall?.id == paywall.id else { return }
        session.unlocked = paywall
        session.paywall = nil
    }
}

/// The activate or pay page as a QR code, or the logo until the backend has a public one.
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

/// The account's plan. It is bought and changed from [PlansView], and cancelled on the phone.
struct PlanCard: View {
    let plan: Entitlements
    let onPlans: () -> Void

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
                : sub == nil ? "Choose a plan here and pay on your phone."
                : "To cancel it, open the IMAXX app on your phone: My Space → Subscription")
                .foregroundStyle(Theme.muted)
            // Nothing to change while a change is waiting, or on a plan from support.
            if sub == nil || (sub?.isSelfServe == true && plan.upcoming == nil) {
                GoldButton(label: sub == nil ? "Choose a plan" : "Change plan", systemImage: "star", action: onPlans)
            }
        }
        .font(.system(size: 24))
        .padding(32)
        .frame(width: 1000, alignment: .leading)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16))
    }
}
