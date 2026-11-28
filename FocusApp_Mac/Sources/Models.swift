import Foundation
import AppKit

struct AppLimit: Codable, Identifiable, Equatable {
    var bundleID: String
    var name: String
    var path: String
    var dailyMinutes: Int      // 0 = illimité
    var sessionMinutes: Int    // 0 = illimité
    var id: String { bundleID }
}

struct InstalledApp: Identifiable, Hashable {
    let id: String
    let name: String
    let path: String
}

struct Config: Codable {
    var limits: [AppLimit]
    var sessionResetMinutes: Int
    // Ancien format (limites par jour civil), conservé pour migration.
    var usage: [String: [String: Int]]
    // Nouveau format : horodatages Unix des secondes d'utilisation.
    var usageEvents: [String: [TimeInterval]]?
    var sessionUsage: [String: Int]?
    var sessionLastUsed: [String: TimeInterval]?
    var restrictionsEnabled: Bool?
    var cooldownSeconds: Int?
    var sessionBlockMinutes: Int?
    var sessionBlockedUntil: [String: TimeInterval]?
}

enum BlockReason { case daily, session }
enum AppStatus { case allowed, soon, blocked }

enum Persistence {
    static var fileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("FocusControl", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("config.json")
    }
    static func load() -> Config? {
        guard let d = try? Data(contentsOf: fileURL) else { return nil }
        return try? JSONDecoder().decode(Config.self, from: d)
    }
    static func save(_ c: Config) {
        if let d = try? JSONEncoder().encode(c) { try? d.write(to: fileURL, options: .atomic) }
    }
}

/// Données qui changent chaque seconde (séparées pour ne pas rafraîchir toute l'UI).
final class Live: ObservableObject {
    @Published var tick = 0
    var session: [String: Int] = [:]
}

final class Store: ObservableObject {
    @Published var limits: [String: AppLimit] = [:]
    @Published var installed: [InstalledApp] = []
    @Published var scanning = false
    @Published var sessionResetMinutes = 5
    @Published var restrictionsEnabled = true
    @Published var cooldownSeconds = 10
    @Published var sessionBlockMinutes = 5
    var sessionBlockedUntil: [String: TimeInterval] = [:]
    // Une entrée par seconde utilisée, horodatée, pour une fenêtre glissante de 24 h.
    var usageEvents: [String: [TimeInterval]] = [:]
    var sessionLastUsed: [String: TimeInterval] = [:]
    let live = Live()

    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f
    }()
    static func dayKey(_ d: Date = Date()) -> String { formatter.string(from: d) }

    init() {
        if let c = Persistence.load() {
            limits = Dictionary(c.limits.map { ($0.bundleID, $0) }, uniquingKeysWith: { a, _ in a })
            sessionResetMinutes = max(1, c.sessionResetMinutes)
            restrictionsEnabled = c.restrictionsEnabled ?? true
            cooldownSeconds = min(120, max(0, c.cooldownSeconds ?? 10))
            sessionBlockMinutes = min(180, max(1, c.sessionBlockMinutes ?? 5))
            sessionBlockedUntil = c.sessionBlockedUntil ?? [:]
            if let events = c.usageEvents {
                usageEvents = events
            } else {
                // Migration prudente de l'ancien compteur journalier : le temps du jour
                // est conservé comme consommé pendant les 24 h suivant la migration.
                let legacyToday = c.usage[Store.dayKey()] ?? [:]
                let now = Date().timeIntervalSince1970
                for (id, seconds) in legacyToday where seconds > 0 {
                    usageEvents[id] = Array(repeating: now, count: min(seconds, 86400))
                }
            }
            live.session = c.sessionUsage ?? [:]
            sessionLastUsed = c.sessionLastUsed ?? [:]
        }
        pruneUsageEvents()
    }

    // MARK: Temps
    func usedToday(_ id: String) -> Int {
        let events = usageEvents[id, default: []]
        let cutoff = Date().timeIntervalSince1970 - 86400
        // Les événements sont ajoutés dans l'ordre : recherche binaire pour
        // éviter de parcourir jusqu'à 86 400 secondes à chaque rafraîchissement.
        var low = 0
        var high = events.count
        while low < high {
            let mid = low + (high - low) / 2
            if events[mid] < cutoff { low = mid + 1 } else { high = mid }
        }
        return events.count - low
    }

    func addUsage(_ id: String, at date: Date = Date()) {
        usageEvents[id, default: []].append(date.timeIntervalSince1970)
        // Évite de conserver les secondes devenues inutiles.
        if usageEvents[id, default: []].count > 86400 {
            usageEvents[id] = Array(usageEvents[id, default: []].suffix(86400))
        }
    }

    private func pruneUsageEvents() {
        let cutoff = Date().timeIntervalSince1970 - 86400
        for id in Array(usageEvents.keys) {
            let recent = usageEvents[id, default: []].filter { $0 >= cutoff }
            if recent.isEmpty { usageEvents[id] = nil } else { usageEvents[id] = recent }
        }
    }

    func remainingDaily(_ l: AppLimit) -> Int? {
        l.dailyMinutes > 0 ? max(0, l.dailyMinutes * 60 - usedToday(l.bundleID)) : nil
    }
    func remainingSession(_ l: AppLimit) -> Int? {
        l.sessionMinutes > 0 ? max(0, l.sessionMinutes * 60 - (live.session[l.bundleID] ?? 0)) : nil
    }
    func blockReason(_ l: AppLimit) -> BlockReason? {
        if remainingDaily(l) == 0 { return .daily }
        if remainingSession(l) == 0 { return .session }
        return nil
    }
    func minRemaining(_ l: AppLimit) -> (seconds: Int, reason: BlockReason)? {
        let d = remainingDaily(l)
        let s = remainingSession(l)
        if let d = d, let s = s { return d <= s ? (d, .daily) : (s, .session) }
        if let d = d { return (d, .daily) }
        if let s = s { return (s, .session) }
        return nil
    }
    func status(_ l: AppLimit) -> AppStatus {
        if blockReason(l) != nil { return .blocked }
        if let r = minRemaining(l), r.seconds <= 600 { return .soon }
        return .allowed
    }

    // MARK: Réglages
    func save() {
        pruneUsageEvents()
        Persistence.save(Config(limits: Array(limits.values),
                                sessionResetMinutes: sessionResetMinutes,
                                usage: [:],
                                usageEvents: usageEvents,
                                sessionUsage: live.session,
                                sessionLastUsed: sessionLastUsed,
                                restrictionsEnabled: restrictionsEnabled,
                                cooldownSeconds: cooldownSeconds,
                                sessionBlockMinutes: sessionBlockMinutes,
                                sessionBlockedUntil: sessionBlockedUntil))
    }
    func setTracked(_ app: InstalledApp, _ on: Bool) {
        if on {
            limits[app.id] = AppLimit(bundleID: app.id, name: app.name, path: app.path,
                                      dailyMinutes: 60, sessionMinutes: 0)
        } else {
            limits[app.id] = nil
        }
        save()
    }
    func update(_ l: AppLimit) { limits[l.bundleID] = l; save() }
    func remove(_ id: String) { limits[id] = nil; save() }

    func refreshApps() {
        guard !scanning else { return }
        scanning = true
        let running: [InstalledApp] = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap { a in
                guard let id = a.bundleIdentifier, let url = a.bundleURL else { return nil }
                return InstalledApp(id: id, name: a.localizedName ?? id, path: url.path)
            }
        DispatchQueue.global(qos: .userInitiated).async {
            let apps = AppScanner.scan(extra: running)
            DispatchQueue.main.async {
                self.installed = apps
                self.scanning = false
            }
        }
    }
}
