import AppKit
import ApplicationServices

/// Surveille l'application active chaque seconde, compte le temps, avertit et bloque.
final class Engine {
    private let store: Store
    private let countdown = CountdownPanel()
    private let blockWindow = BlockWindowController()
    private var timer: Timer?
    private var lastFront: String?
    private var graceUntil: [String: Date] = [:]
    private var previousRemaining: [String: (reason: String, seconds: Int)] = [:]
    private var ticks = 0
    private var minimizedForBlock: Set<String> = []

    init(store: Store) { self.store = store }

    func start() {
        let t = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func tick() {
        if !store.restrictionsEnabled {
            blockWindow.hide()
            countdown.hide()
        }
        let now = Date()
        let nowSeconds = now.timeIntervalSince1970
        let fid = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        let resetAfter = TimeInterval(store.sessionResetMinutes * 60)

        // Déverrouille les applications à la fin du blocage après session.
        for (id, until) in Array(store.sessionBlockedUntil) where nowSeconds >= until {
            store.sessionBlockedUntil[id] = nil
            store.live.session[id] = 0
            store.sessionLastUsed[id] = nil
            previousRemaining[id] = nil
            store.save()
        }

        // Réinitialise les sessions après une absence suffisamment longue,
        // y compris si FocusControl a été fermé puis relancé.
        for (id, last) in Array(store.sessionLastUsed) {
            if id != fid && store.sessionBlockedUntil[id] == nil && nowSeconds - last >= resetAfter {
                store.live.session[id] = 0
                store.sessionLastUsed[id] = nil
                previousRemaining[id] = nil
            }
        }

        // Changement d'app : une app déjà bloquée bénéficie de 10 secondes
        // à chaque réouverture pour permettre la sauvegarde du travail.
        if fid != lastFront {
            lastFront = fid
            if store.restrictionsEnabled, let id = fid, let l = store.limits[id], store.blockReason(l) != nil {
                graceUntil[id] = now.addingTimeInterval(TimeInterval(store.cooldownSeconds))
                minimizedForBlock.remove(id)
                blockWindow.hide()
            }
        }

        if let id = fid, let l = store.limits[id] {
            if !store.restrictionsEnabled {
                countdown.hide()
                blockWindow.hide()
                store.addUsage(id, at: now)
                store.live.session[id, default: 0] += 1
                store.sessionLastUsed[id] = nowSeconds
            } else if let reason = store.blockReason(l) {
                // La fenêtre de grâce est accordée à chaque réouverture, sans
                // remettre à zéro le chronomètre de blocage déjà commencé.
                if let g = graceUntil[id], now < g {
                    let left = Int(ceil(g.timeIntervalSince(now)))
                    countdown.show(title: l.name,
                                   subtitle: "Sauvegarde ton travail avant le blocage",
                                   text: formatClock(left), urgent: true)
                } else {
                    countdown.hide()
                    minimizeFrontWindow(of: id)
                    if reason == .session {
                        if store.sessionBlockedUntil[id] == nil {
                            store.sessionBlockedUntil[id] = nowSeconds + TimeInterval(store.sessionBlockMinutes * 60)
                            store.save()
                        }
                        if let until = store.sessionBlockedUntil[id], nowSeconds >= until {
                            store.sessionBlockedUntil[id] = nil
                            store.live.session[id] = 0
                            store.sessionLastUsed[id] = nil
                            store.save()
                        } else {
                            let until = store.sessionBlockedUntil[id] ?? nowSeconds
                            let wait = max(1, Int(ceil((until - nowSeconds) / 60)))
                            presentBlock(l, reason: reason, now: now, waitMinutes: wait)
                        }
                    } else {
                        presentBlock(l, reason: reason, now: now)
                    }
                }
            } else {
                store.addUsage(id, at: now)
                store.live.session[id, default: 0] += 1
                store.sessionLastUsed[id] = nowSeconds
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
        guard let r = store.minRemaining(l) else {
            countdown.hide()
            previousRemaining[l.bundleID] = nil
            return
        }
        let label = r.reason == .daily ? "limite journalière" : "limite de session"

        if r.seconds <= 600 {
            countdown.show(title: l.name, subtitle: "Temps restant — " + label,
                           text: formatClock(r.seconds), urgent: r.seconds <= 60)
        } else {
            countdown.hide()
        }

        // Déclenche les alertes au franchissement des paliers, sans dépendre
        // d'une égalité exacte entre le compteur et un multiple de 60/300.
        let reasonKey = r.reason == .daily ? "daily" : "session"
        let previous = previousRemaining[l.bundleID]
        let crossed: Bool
        if let previous = previous, previous.reason == reasonKey {
            if previous.seconds > 600 && r.seconds <= 600 {
                crossed = true
            } else if previous.seconds > 300 && r.seconds <= 300 {
                crossed = true
            } else if r.seconds <= 300 {
                crossed = previous.seconds > r.seconds && previous.seconds / 60 != r.seconds / 60
            } else {
                crossed = previous.seconds > r.seconds && previous.seconds / 300 != r.seconds / 300
            }
        } else {
            crossed = r.seconds == 600 || r.seconds == 300
        }
        previousRemaining[l.bundleID] = (reasonKey, r.seconds)

        if crossed {
            let remText = r.seconds > 600 ? "\(r.seconds / 60) min" : formatClock(r.seconds)
            Notifier.post(title: l.name, body: "Il reste \(remText) avant la \(label).")
            NSSound.beep()
        }
    }

    /// Minimise la fenêtre active de l'application limitée sans quitter ni masquer son processus.
    /// macOS demande l'autorisation Accessibilité pour contrôler la fenêtre d'une autre application.
    private func minimizeFrontWindow(of bundleID: String) {
        guard !minimizedForBlock.contains(bundleID) else { return }
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first else { return }
        let appElement = AXUIElementCreateApplication(app.processIdentifier)

        var focusedValue: CFTypeRef?
        let focusedError = AXUIElementCopyAttributeValue(appElement, kAXFocusedWindowAttribute as CFString, &focusedValue)
        var window: AXUIElement?
        if focusedError == .success, let focusedValue = focusedValue {
            window = (focusedValue as! AXUIElement)
        } else {
            var windowsValue: CFTypeRef?
            if AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &windowsValue) == .success,
               let windows = windowsValue as? [AXUIElement] {
                window = windows.first
            }
        }

        guard let targetWindow = window else { return }
        let result = AXUIElementSetAttributeValue(targetWindow, kAXMinimizedAttribute as CFString, kCFBooleanTrue)
        if result == .success {
            minimizedForBlock.insert(bundleID)
        } else if !AXIsProcessTrusted() {
            // Le système affichera la demande d'autorisation au prochain contrôle explicite.
            _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeRetainedValue() as String: true] as CFDictionary)
        }
    }

    private func presentBlock(_ l: AppLimit, reason: BlockReason, now: Date, waitMinutes: Int? = nil) {
        let message: String
        switch reason {
        case .daily:
            message = "Limite des dernières 24 heures atteinte (\(l.dailyMinutes) min).\nLe temps se libérera progressivement lorsque les minutes utilisées sortiront de la période glissante de 24 h."
        case .session:
            let wait = waitMinutes ?? store.sessionBlockMinutes
            message = "Quota de session atteint (\(l.sessionMinutes) min).\nApplication bloquée pendant encore \(wait) min. Elle sera ensuite déverrouillée automatiquement."
        }
        blockWindow.show(name: l.name, message: message, icon: IconCache.icon(l.path))
        // L'application suivie n'est jamais masquée ni quittée : fenêtres et documents restent ouverts.
    }
}
