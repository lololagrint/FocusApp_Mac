import SwiftUI
import AppKit

enum IconCache {
    private static let cache = NSCache<NSString, NSImage>()
    static func icon(_ path: String) -> NSImage {
        if let i = cache.object(forKey: path as NSString) { return i }
        let i = NSWorkspace.shared.icon(forFile: path)
        i.size = NSSize(width: 32, height: 32)
        cache.setObject(i, forKey: path as NSString)
        return i
    }
}

func formatClock(_ seconds: Int) -> String {
    let s = max(0, seconds)
    if s >= 3600 { return String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60) }
    return String(format: "%02d:%02d", s / 60, s % 60)
}

struct ContentView: View {
    @ObservedObject var store: Store
    var body: some View {
        TabView {
            DashboardView(store: store)
                .tabItem { Label("Suivi", systemImage: "timer") }
            AppsView(store: store)
                .tabItem { Label("Applications", systemImage: "square.grid.2x2") }
        }
        .padding(8)
        .frame(minWidth: 820, minHeight: 520)
    }
}

// MARK: Tableau de bord
struct DashboardView: View {
    @ObservedObject var store: Store
    var body: some View {
        let items = store.limits.values.sorted {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
        VStack(spacing: 8) {
            if items.isEmpty {
                Spacer()
                Text("Aucune application suivie.\nVa dans l'onglet « Applications » pour en sélectionner.")
                    .multilineTextAlignment(.center)
                    .foregroundColor(.secondary)
                Spacer()
            } else {
                List {
                    ForEach(items) { l in
                        AppRow(store: store, live: store.live, limit: l)
                            .padding(.vertical, 4)
                    }
                }
            }
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Toggle("Activer les restrictions", isOn: Binding(
                        get: { store.restrictionsEnabled },
                        set: { store.restrictionsEnabled = $0; store.save() }
                    ))
                    Spacer()
                    Stepper(value: Binding(
                        get: { store.cooldownSeconds },
                        set: { store.cooldownSeconds = $0; store.save() }
                    ), in: 0...120) {
                        Text("Délai de grâce : \(store.cooldownSeconds) s")
                    }
                }
                HStack {
                    Stepper(value: Binding(get: { store.sessionResetMinutes },
                                           set: { store.sessionResetMinutes = $0; store.save() }),
                            in: 1...120) {
                        Text("Réinitialiser la session après \(store.sessionResetMinutes) min d'absence")
                    }
                    Spacer()
                }
                HStack {
                    Stepper(value: Binding(
                        get: { store.sessionBlockMinutes },
                        set: { store.sessionBlockMinutes = $0; store.save() }
                    ), in: 1...180) {
                        Text("Blocage après session : \(store.sessionBlockMinutes) min")
                    }
                    Spacer()
                }
            }
            .padding(.horizontal, 8)
        }
    }
}

struct StatusBadge: View {
    let status: AppStatus
    var body: some View {
        let (text, color): (String, Color) = {
            switch status {
            case .allowed: return ("Autorisée", .green)
            case .soon: return ("Bientôt bloquée", .orange)
            case .blocked: return ("Bloquée", .red)
            }
        }()
        return Text(text)
            .font(.caption)
            .padding(.horizontal, 8).padding(.vertical, 2)
            .background(Capsule().fill(color.opacity(0.25)))
            .foregroundColor(color)
    }
}

struct AppRow: View {
    @ObservedObject var store: Store
    @ObservedObject var live: Live
    let limit: AppLimit

    var body: some View {
        let used = store.usedToday(limit.bundleID)
        let sess = live.session[limit.bundleID] ?? 0
        let dailyLimitText = limit.dailyMinutes > 0 ? "\(limit.dailyMinutes) min" : "illimité"
        let dailyLeft = store.remainingDaily(limit).map { formatClock($0) } ?? "—"
        let sessionLimitText = limit.sessionMinutes > 0 ? "\(limit.sessionMinutes) min" : "illimitée"
        let sessionLeft = store.remainingSession(limit).map { formatClock($0) } ?? "—"
        HStack(spacing: 12) {
            Image(nsImage: IconCache.icon(limit.path)).resizable().frame(width: 36, height: 36)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(limit.name).font(.headline)
                    StatusBadge(status: store.status(limit))
                }
                if limit.dailyMinutes > 0 {
                    ProgressView(value: min(1.0, Double(used) / Double(limit.dailyMinutes * 60)))
                }
                Text("Aujourd'hui : \(formatClock(used)) sur \(dailyLimitText) — restant : \(dailyLeft)")
                    .font(.caption)
                Text("Session : \(formatClock(sess)) sur \(sessionLimitText) — restant : \(sessionLeft)")
                    .font(.caption).foregroundColor(.secondary)
            }
            Spacer()
            VStack(alignment: .leading, spacing: 4) {
                Stepper(value: binding(\.dailyMinutes), in: 0...1440, step: 5) {
                    Text(limit.dailyMinutes == 0 ? "Jour : illimité" : "Jour : \(limit.dailyMinutes) min")
                        .frame(width: 120, alignment: .leading)
                }
                HStack(spacing: 5) {
                    Button(action: decreaseSessionLimit) {
                        Image(systemName: "minus.circle")
                    }
                    .disabled(limit.sessionMinutes == 0)
                    Text(limit.sessionMinutes == 0 ? "Session : illimitée" : "Session : \(limit.sessionMinutes) min")
                        .frame(width: 120, alignment: .leading)
                    Button(action: increaseSessionLimit) {
                        Image(systemName: "plus.circle")
                    }
                }
                .buttonStyle(PlainButtonStyle())
                .help("Réglage par 1 min jusqu'à 5 min, puis par 5 min")
            }
            Button(action: { store.remove(limit.bundleID) }) {
                Image(systemName: "xmark.circle")
            }
            .help("Ne plus suivre cette application")
        }
    }

    private func binding(_ kp: WritableKeyPath<AppLimit, Int>) -> Binding<Int> {
        Binding(get: { store.limits[limit.bundleID]?[keyPath: kp] ?? 0 },
                set: { v in
                    guard var l = store.limits[limit.bundleID] else { return }
                    l[keyPath: kp] = v
                    store.update(l)
                })
    }

    private func setSessionLimit(_ value: Int) {
        guard var l = store.limits[limit.bundleID] else { return }
        l.sessionMinutes = min(1440, max(0, value))
        store.update(l)
    }

    private func decreaseSessionLimit() {
        let value = limit.sessionMinutes
        setSessionLimit(value <= 5 ? value - 1 : max(5, value - 5))
    }

    private func increaseSessionLimit() {
        let value = limit.sessionMinutes
        setSessionLimit(value < 5 ? value + 1 : value + 5)
    }
}

// MARK: Sélection des applications
struct AppsView: View {
    @ObservedObject var store: Store
    @State private var query = ""

    var body: some View {
        let filtered = query.isEmpty ? store.installed
            : store.installed.filter { $0.name.localizedCaseInsensitiveContains(query) }
        VStack(spacing: 8) {
            HStack {
                TextField("Rechercher une application…", text: $query)
                    .textFieldStyle(RoundedBorderTextFieldStyle())
                Button("Actualiser") { store.refreshApps() }
                if store.scanning { ProgressView().scaleEffect(0.5) }
            }
            HStack {
                Text("\(filtered.count) application(s) affichée(s) — \(store.limits.count) suivie(s)")
                    .font(.caption).foregroundColor(.secondary)
                Spacer()
            }
            List(filtered) { app in
                HStack(spacing: 10) {
                    Image(nsImage: IconCache.icon(app.path)).resizable().frame(width: 28, height: 28)
                    Text(app.name)
                    Spacer()
                    Toggle("", isOn: Binding(get: { store.limits[app.id] != nil },
                                             set: { store.setTracked(app, $0) }))
                        .labelsHidden()
                }
            }
        }
    }
}
