import Foundation

enum AppScanner {
    /// Parcourt les emplacements habituels sans limite artificielle de profondeur
    /// ni de nombre d'applications.
    static func scan(extra: [InstalledApp]) -> [InstalledApp] {
        let fm = FileManager.default
        let roots = [
            "/Applications",
            "/System/Applications",
            "/System/Library/CoreServices/Applications",
            "/Library",
            NSHomeDirectory() + "/Applications"
        ]
        let ownID = Bundle.main.bundleIdentifier
        var found: [String: InstalledApp] = [:]

        func isTrue(_ v: Any?) -> Bool {
            if let b = v as? Bool { return b }
            if let s = v as? String { return s == "1" || s.lowercased() == "true" }
            if let n = v as? NSNumber { return n.boolValue }
            return false
        }

        func consider(_ url: URL) {
            guard let bundle = Bundle(url: url),
                  let id = bundle.bundleIdentifier,
                  id != ownID else { return }
            let info = bundle.infoDictionary ?? [:]
            if isTrue(info["LSUIElement"]) || isTrue(info["LSBackgroundOnly"]) { return }
            if found[id] != nil { return }
            var name = fm.displayName(atPath: url.path)
            if name.hasSuffix(".app") { name = String(name.dropLast(4)) }
            found[id] = InstalledApp(id: id, name: name, path: url.path)
        }

        for root in roots {
            var isDirectory: ObjCBool = false
            guard fm.fileExists(atPath: root, isDirectory: &isDirectory),
                  isDirectory.boolValue else { continue }
            let url = URL(fileURLWithPath: root, isDirectory: true)
            guard let en = fm.enumerator(at: url,
                                         includingPropertiesForKeys: [.isDirectoryKey],
                                         options: [.skipsHiddenFiles, .skipsPackageDescendants],
                                         errorHandler: { _, _ in true }) else { continue }
            for case let item as URL in en {
                if item.pathExtension.lowercased() == "app" {
                    en.skipDescendants()
                    consider(item)
                }
            }
        }

        for app in extra where found[app.id] == nil && app.id != ownID {
            found[app.id] = app
        }
        return found.values.sorted {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }
}
