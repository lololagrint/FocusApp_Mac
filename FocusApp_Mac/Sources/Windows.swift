import AppKit
import SwiftUI
import UserNotifications

// MARK: Notifications
enum Notifier {
    private static var available: Bool { Bundle.main.bundleURL.pathExtension == "app" }
    static func setup() {
        guard available else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }
    static func post(title: String, body: String) {
        guard available else { return }
        let c = UNMutableNotificationContent()
        c.title = title
        c.body = body
        let r = UNNotificationRequest(identifier: UUID().uuidString, content: c, trigger: nil)
        UNUserNotificationCenter.current().add(r, withCompletionHandler: nil)
    }
}

// MARK: Fenêtre de blocage
final class BlockModel: ObservableObject {
    @Published var appName = ""
    @Published var message = ""
    @Published var icon: NSImage?
}

final class BlockWindowController {
    private var window: NSWindow?
    private let model = BlockModel()

    func show(name: String, message: String, icon: NSImage) {
        model.appName = name
        model.message = message
        model.icon = icon
        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 325, height: 213),
                             styleMask: [.titled], backing: .buffered, defer: false)
            w.title = "FocusControl"
            w.isReleasedWhenClosed = false
            w.level = .screenSaver
            w.isOpaque = false
            w.backgroundColor = .clear
            w.alphaValue = 0.88
            w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            w.standardWindowButton(.closeButton)?.isHidden = true
            w.standardWindowButton(.miniaturizeButton)?.isHidden = true
            w.standardWindowButton(.zoomButton)?.isHidden = true
            w.contentView = NSHostingView(rootView: BlockView(model: model, onClose: { [weak self] in self?.hide() }))
            w.center()
            window = w
        }
        // Ne pas activer FocusControl : cela évite de perturber le changement
        // d'espace lorsque l'application cible était en plein écran.
        window?.orderFrontRegardless()
    }

    func hide() { window?.orderOut(nil) }
}

// MARK: Compte à rebours flottant
final class CountdownModel: ObservableObject {
    @Published var title = ""
    @Published var subtitle = ""
    @Published var text = ""
    @Published var urgent = false
}

final class CountdownPanel {
    private var panel: NSPanel?
    private let model = CountdownModel()
    private var isDismissed = false

    func show(title: String, subtitle: String, text: String, urgent: Bool) {
        model.title = title
        model.subtitle = subtitle
        model.text = text
        model.urgent = urgent
        if panel == nil {
            let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 130, height: 58),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            p.level = .floating
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = true
            // Les clics sont activés pour permettre d'utiliser le bouton de masquage.
            p.ignoresMouseEvents = false
            p.hidesOnDeactivate = false
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            p.contentView = NSHostingView(rootView: CountdownView(model: model, onHide: { [weak self] in
                self?.dismiss()
            }))
            panel = p
        }
        guard let p = panel, !isDismissed else { return }
        if !p.isVisible, let s = NSScreen.main {
            let f = s.visibleFrame
            p.setFrameOrigin(NSPoint(x: f.maxX - 130 - 8, y: f.maxY - 58 - 8))
        }
        p.orderFrontRegardless()
    }

    // Masquage temporaire par le bouton : le compteur ne réapparaît pas à chaque tick.
    private func dismiss() {
        isDismissed = true
        panel?.orderOut(nil)
    }

    // Appelé lorsque le compteur n'est plus nécessaire : un prochain compteur pourra réapparaître.
    func hide() {
        isDismissed = false
        panel?.orderOut(nil)
    }
}

struct BlockView: View {
    @ObservedObject var model: BlockModel
    var onClose: () -> Void
    var body: some View {
        VStack(spacing: 6) {
            if let icon = model.icon {
                Image(nsImage: icon).resizable().frame(width: 40, height: 40)
            }
            Text("Application bloquée").font(.system(size: 19, weight: .bold))
            Text(model.appName).font(.system(size: 15, weight: .medium))
            Text(model.message)
                .font(.system(size: 12.5))
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
            Button("OK", action: onClose).controlSize(.small)
        }
        .foregroundColor(.white)
        .padding(12.5)
        .frame(width: 325, height: 213)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.black.opacity(0.48)))
    }
}

struct CountdownView: View {
    @ObservedObject var model: CountdownModel
    var onHide: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 2) {
                Text(model.title)
                    .font(.system(size: 9, weight: .semibold))
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 0)
                Button(action: onHide) {
                    Image(systemName: "xmark")
                        .font(.system(size: 8, weight: .bold))
                        .frame(width: 12, height: 12)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PlainButtonStyle())
                .help("Masquer le compteur")
            }
            Text(model.subtitle)
                .font(.system(size: 7))
                .lineLimit(1)
                .truncationMode(.tail)
            Text(model.text)
                .font(.system(size: 17, weight: .bold, design: .monospaced))
                .lineLimit(1)
        }
        .foregroundColor(.white)
        .padding(5)
        .frame(width: 130, height: 58, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8)
            .fill(model.urgent ? Color.red.opacity(0.68) : Color.black.opacity(0.58)))
    }
}
