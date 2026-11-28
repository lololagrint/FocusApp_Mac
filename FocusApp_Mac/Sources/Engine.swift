import AppKit

/// Surveille l'application active chaque seconde, compte le temps, avertit et bloque.
final class Engine {
    private let store: Store
    private let countdown = CountdownPanel()
    private let blockWindow = BlockWindowController()
    private var timer: Timer?
    private var lastFront: String?
    private var lastFrontAt: [String: Date] = [:]
    private var graceUntil: [String: Date] = [:]
    private var lastWarned: [String: String] = [:]
    private var ticks = 0

    init(store: Store) { self.store = store }

    func start() {
        let t = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func tick() {
        let now = Date()
        let fid = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        let resetAfter = TimeInterval(store.sessionResetMinutes * 60)

        // Une session se termine après une absence assez longue de l'app au premier plan.
        for (id, last) in lastFrontAt where id != fid {
            if now.timeIntervalSince(last) >= resetAfter {
                store.live.session[id] = 0
                lastFrontAt[id] = nil
                lastWarned[id] = nil
            }
        }

        // Changement d'app : si on revient sur une app bloquée -> 10 s de grâce.
        if fid != lastFront {
            lastFront = fid
            if let id = fid, let l = store.limits[id], store.blockReason(l) != nil {
                graceUntil[id] = now.addingTimeInterval(10)
                blockWindow.hide()
            }
        }

        if let id = fid, let l = store.limits[id] {
            if let reason = store.blockReason(l) {
                if let g = graceUntil[id], now < g {
                    let left = Int(ceil(g.timeIntervalSince(now)))
                    countdown.show(title: l.name,
                                   subtitle: "Sauvegarde ton travail avant le blocage",
                                   text: formatClock(left), urgent: true)
                } else {
                    countdown.hide()
                    presentBlock(l, reason: reason, now: now)
                }
            } else {
                store.addUsage(id)
                store.live.session[id, default: 0] += 1
                lastFrontAt[id] = now
                warn(l)
            }
        } else {
            countdown.hide()
        }

        ticks += 1
        if ticks % 15 == 0 { store.save() }
        store.live.tick += 1
    }

    private func warn(_ l: AppLimit) {
        guard let r = store.minRemaining(l) else { countdown.hide(); return }
        let label = r.reason == .daily ? "limite journalière" : "limite de session"

        if r.seconds <= 600 {
            countdown.show(title: l.name, subtitle: "Temps restant — " + label,
                           text: formatClock(r.seconds), urgent: r.seconds <= 60)
        } else {
            countdown.hide()
        }

        // Toutes les 5 min, puis toutes les minutes sous 5 min (10:00, 05:00, 04:00 ... 00:00)
        let interval = r.seconds > 300 ? 300 : 60
        let key = "\(r.reason):\(r.seconds)"
        if r.seconds % interval == 0 && lastWarned[l.bundleID] != key {
            lastWarned[l.bundleID] = key
            let remText = r.seconds > 600 ? "\(r.seconds / 60) min" : formatClock(r.seconds)
            let body = r.seconds == 0 ? "Temps écoulé (\(label))." : "Il reste \(remText) avant la \(label)."
            Notifier.post(title: l.name, body: body)
            NSSound.beep()
        }
    }

    private func presentBlock(_ l: AppLimit, reason: BlockReason, now: Date) {
        let message: String
        switch reason {
        case .daily:
            message = "Limite journalière atteinte (\(l.dailyMinutes) min).\nL'application sera de nouveau disponible demain, après minuit."
        case .session:
            let away = now.timeIntervalSince(lastFrontAt[l.bundleID] ?? now)
            let wait = max(1, Int(ceil((TimeInterval(store.sessionResetMinutes * 60) - away) / 60)))
            message = "Limite de session atteinte (\(l.sessionMinutes) min).\nFais une pause d'environ \(wait) min sans utiliser cette application."
        }
        blockWindow.show(name: l.name, message: message, icon: IconCache.icon(l.path))
        for a in NSRunningApplication.runningApplications(withBundleIdentifier: l.bundleID) { a.hide() }
    }
}
