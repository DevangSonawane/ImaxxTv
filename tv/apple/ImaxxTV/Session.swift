import Foundation
import Security
import SwiftUI

/// Sign-in for the Apple TV app: device code approved on the phone, then a profile.
/// Every API call reads its token and profile id from here.
@MainActor
final class TVSession: ObservableObject {
    static let shared = TVSession()

    enum Stage { case signedOut, choosingProfile, watching }
    enum Tab: Hashable { case home, search, mySpace, account }

    struct User: Codable { var name: String?; var email: String?; var phone: String? }
    struct Profile: Codable, Identifiable, Hashable {
        let id: String
        let name: String
        var avatar: String?
        var isKids: Bool?
        var requiresPin: Bool?
    }
    private struct Saved: Codable {
        var accessToken: String
        var refreshToken: String
        var user: User?
    }
    private struct Tokens: Decodable { let accessToken: String; let refreshToken: String? }
    private struct Profiles: Decodable { let profiles: [Profile] }

    @Published private(set) var stage: Stage
    @Published private(set) var profile: Profile?
    @Published private(set) var profiles: [Profile] = []
    @Published var tab = Tab.home
    /// Shown once on the next screen ("You were signed out…").
    @Published var notice: String?

    /// The last entitlements (Account tab, paywall).
    @Published private(set) var plan: Entitlements?
    /// The open paywall, and the one whose title plays once it has closed.
    @Published var paywall: Paywall?
    var unlocked: Paywall?
    /// "Too many screens", and the one whose title plays once a device was stopped.
    @Published var screenLimit: ScreenLimit?
    var freed: ScreenLimit?
    /// Why the sign-in ended; shown next to the new code.
    @Published private(set) var expiredReason: String?

    private var saved: Saved? { didSet { Keychain.write(saved) } }
    private var refreshing: Task<Bool, Error>?

    private init() {
        let s = Keychain.read(Saved.self)
        saved = s
        stage = s == nil ? .signedOut : .choosingProfile
    }

    var user: User? { saved?.user }
    var isSignedIn: Bool { saved != nil }

    var headers: [String: String] {
        guard let saved else { return [:] }
        var h = ["Authorization": "Bearer \(saved.accessToken)"]
        if let profile { h["X-Profile-Id"] = profile.id }
        return h
    }

    // MARK: Device code

    struct DeviceCode: Decodable {
        let deviceCode: String
        let userCode: String
        let verificationUrl: String?
        let verificationUrlComplete: String?
        let expiresIn: Int?
        let interval: Int?

        /// Nil while the backend still points the activate page at localhost.
        var publicUrl: String? { Self.ifPublic(verificationUrl) }
        /// For the QR code: the activate page with the code filled in.
        var qrUrl: String? { Self.ifPublic(verificationUrlComplete) }

        private static func ifPublic(_ url: String?) -> String? {
            guard let host = url.flatMap(URL.init(string:))?.host, host != "localhost", host != "127.0.0.1" else { return nil }
            return url
        }
    }

    /// The tokens sit next to `status`, or in a nested object.
    private struct Poll: Decodable {
        let status: String
        var login: Saved?

        private struct Key: CodingKey {
            var stringValue: String
            var intValue: Int? { nil }
            init?(stringValue: String) { self.stringValue = stringValue }
            init?(intValue: Int) { nil }
        }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: Key.self)
            status = try c.decode(String.self, forKey: Key(stringValue: "status")!)
            let user = try? c.decode(User.self, forKey: Key(stringValue: "user")!)
            login = (try? Saved(from: decoder)) ?? c.allKeys.lazy.compactMap { try? c.decode(Saved.self, forKey: $0) }.first
            if login?.user == nil { login?.user = user }
        }
    }

    func startCode() async throws -> DeviceCode {
        try await CatalogueAPI.send("POST", "/auth/device/code", body: ["device": [
            "deviceId": Keychain.deviceId, "platform": "tvos", "deviceName": "Apple TV", "appVersion": AppStatus.version,
        ]], auth: false, as: DeviceCode.self)
    }

    /// Waits for the phone. True once signed in, false when the code expired.
    func waitForApproval(of code: DeviceCode) async throws -> Bool {
        let until = Date().addingTimeInterval(TimeInterval(code.expiresIn ?? 600))
        let every = TimeInterval(code.interval ?? 5)
        var wait = every
        while Date() < until {
            try await Task.sleep(for: .seconds(wait))
            wait = every
            do {
                let p = try await CatalogueAPI.send(
                    "POST", "/auth/device/token", body: ["deviceCode": code.deviceCode], auth: false, as: Poll.self)
                if p.status == "expired" { return false }
                guard p.status == "approved" else { continue }
                guard let login = p.login else {
                    throw APIError(code: "INTERNAL_ERROR", message: "Sign-in failed. Please try again.")
                }
                saved = login
                if login.user == nil { saved?.user = try? await CatalogueAPI.get("/me", as: User.self) }
                profile = nil
                expiredReason = nil
                stage = .choosingProfile
                return true
            } catch let e as APIError {
                if e.status == 429 { wait = every * 2 } else if e.status != 0 && e.status < 500 { throw e }
            }
        }
        return false
    }

    // MARK: Profiles

    func loadProfiles() async throws {
        profiles = try await CatalogueAPI.get("/profiles", as: Profiles.self).profiles
    }

    func unlock(_ p: Profile, pin: String) async throws {
        _ = try await CatalogueAPI.send("POST", "/profiles/\(p.id)/verify-pin", body: ["pin": pin], as: CatalogueAPI.Empty.self)
    }

    /// Throws `PROFILE_LOCKED` when the PIN is needed first.
    func select(_ p: Profile) async throws {
        profile = try await CatalogueAPI.get("/profiles/\(p.id)", as: Profile.self)
        tab = .home
        stage = .watching
    }

    func switchProfile() {
        guard isSignedIn else { return }
        stage = .choosingProfile
    }

    func signOut() async {
        _ = try? await CatalogueAPI.send("POST", "/auth/logout", as: CatalogueAPI.Empty.self)
        clear()
    }

    // MARK: Plan

    @discardableResult
    func loadPlan() async throws -> Entitlements {
        let now = try await Entitlements.load()
        if now != plan { plan = now }
        return now
    }

    /// The paywall has closed: play if something was bought.
    func paywallClosed() {
        let p = unlocked
        unlocked = nil
        p?.retry()
    }

    func screenLimitClosed() {
        let l = freed
        freed = nil
        l?.retry()
    }

    // MARK: Called by CatalogueAPI

    /// `401 TOKEN_EXPIRED`: one refresh shared by every waiting call (refresh tokens are single-use).
    /// False when the sign-in is gone; throws when offline.
    func refresh() async throws -> Bool {
        if let refreshing { return try await refreshing.value }
        let task = Task { () throws -> Bool in
            guard let rt = saved?.refreshToken else { return false }
            do {
                let t = try await CatalogueAPI.send(
                    "POST", "/auth/refresh", body: ["refreshToken": rt], auth: false, as: Tokens.self)
                saved?.accessToken = t.accessToken
                if let r = t.refreshToken { saved?.refreshToken = r }
                return true
            } catch let e as APIError where e.status == 429 || e.status >= 500 || e.status == 0 {
                throw e // the server is busy or down: still signed in
            } catch is APIError { return false }
        }
        refreshing = task
        defer { refreshing = nil }
        return try await task.value
    }

    func expire(_ reason: String = "You were signed out. Please sign in again.") {
        guard isSignedIn else { return }
        expiredReason = reason
        notice = reason
        clear()
    }

    /// `403 PROFILE_LOCKED`: the 12-hour unlock ran out. Back to the profiles, where the PIN pad is.
    func locked() {
        guard stage == .watching else { return }
        paywall = nil
        screenLimit = nil
        notice = "This profile is locked. Enter its PIN again."
        profile = nil
        stage = .choosingProfile
    }

    private func clear() {
        saved = nil
        profile = nil
        profiles = []
        plan = nil
        paywall = nil
        screenLimit = nil
        Inbox.shared.clear()
        tab = .home
        stage = .signedOut
    }
}

/// Tokens and this Apple TV's id. If the keychain refuses (unsigned simulator builds),
/// the sign-in simply doesn't survive a restart.
enum Keychain {
    private static func query(_ key: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "tv.imaxx.session",
         kSecAttrAccount as String: key]
    }

    private static func data(_ key: String) -> Data? {
        var q = query(key)
        q[kSecReturnData as String] = true
        var out: CFTypeRef?
        return SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess ? out as? Data : nil
    }

    private static func set(_ key: String, _ value: Data?) {
        SecItemDelete(query(key) as CFDictionary)
        guard let value else { return }
        var q = query(key)
        q[kSecValueData as String] = value
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(q as CFDictionary, nil)
    }

    static func read<T: Decodable>(_ type: T.Type) -> T? { data("tokens").flatMap { try? JSONDecoder().decode(type, from: $0) } }
    static func write<T: Encodable>(_ value: T?) { set("tokens", value.flatMap { try? JSONEncoder().encode($0) }) }

    static let deviceId: String = {
        if let d = data("device"), let id = String(data: d, encoding: .utf8) { return id }
        let id = UUID().uuidString.lowercased()
        set("device", Data(id.utf8))
        return id
    }()
}
