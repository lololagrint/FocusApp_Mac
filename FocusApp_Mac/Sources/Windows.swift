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
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 260, height: 170),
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
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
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

    func show(title: String, subtitle: String, text: String, urgent: Bool) {
        model.title = title
        model.subtitle = subtitle
        model.text = text
        model.urgent = urgent
        if panel == nil {
            let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 260, height: 100),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            p.level = .floating
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = true
            p.ignoresMouseEvents = true
            p.hidesOnDeactivate = false
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            p.contentView = NSHostingView(rootView: CountdownView(model: model))
            panel = p
        }
        guard let p = panel else { return }
        if !p.isVisible, let s = NSScreen.main {
            let f = s.visibleFrame
            p.setFrameOrigin(NSPoint(x: f.maxX - 260 - 16, y: f.maxY - 100 - 16))
        }
        p.orderFrontRegardless()
    }

    func hide() { panel?.orderOut(nil) }
}

struct BlockView: View {
    @ObservedObject var model: BlockModel
    var onClose: () -> Void
    var body: some View {
        VStack(spacing: 5) {
            if let icon = model.icon {
                Image(nsImage: icon).resizable().frame(width: 32, height: 32)
            }
            Text("Application bloquée").font(.system(size: 15, weight: .bold))
            Text(model.appName).font(.system(size: 12, weight: .medium))
            Text(model.message)
                .font(.system(size: 10))
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
            Button("OK", action: onClose).controlSize(.small)
        }
        .foregroundColor(.white)
        .padding(10)
        .frame(width: 260, height: 170)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.black.opacity(0.48)))
    }
}

struct CountdownView: View {
    @ObservedObject var model: CountdownModel
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(model.title).font(.headline)
            Text(model.subtitle).font(.caption)
            Text(model.text).font(.system(size: 34, weight: .bold, design: .monospaced))
        }
        .foregroundColor(.white)
        .padding(14)
        .frame(width: 260, height: 100, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12)
            .fill(model.urgent ? Color.red.opacity(0.92) : Color.black.opacity(0.82)))
    }
}
