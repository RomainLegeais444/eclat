import Foundation
import AppKit

struct AppInfo: Identifiable {
    var id: String { url.path }
    let url: URL
    let name: String
    let bundleID: String
    let size: Int64
    let lastUsed: Date?
    let protected: Bool
}

enum AppsEngine {
    static let removableApple: [String] = ["com.apple.dt.Xcode", "com.apple.iWork.", "com.apple.garageband", "com.apple.iMovieApp", "com.apple.configurator"]

    static func appURLs(_ dirs: [String]) -> [URL] {
        var out: [URL] = []
        for d in dirs {
            for u in FS.children(URL(fileURLWithPath: d)) {
                if u.pathExtension == "app" { out.append(u) }
                else if FS.isDir(u) { out += FS.children(u).filter { $0.pathExtension == "app" } }
            }
        }
        return out
    }

    static func bundleID(_ url: URL) -> String { Bundle(url: url)?.bundleIdentifier ?? "" }

    static func list() -> [AppInfo] {
        let urls = appURLs(["/Applications", FS.h("Applications").path])
        let sizes = FS.sizes(urls)
        return urls.enumerated().map { i, u in
            let id = bundleID(u)
            var used: Date?
            if let item = MDItemCreateWithURL(nil, u as CFURL) { used = MDItemCopyAttribute(item, kMDItemLastUsedDate) as? Date }
            let apple = id.hasPrefix("com.apple.") && !removableApple.contains { id.hasPrefix($0) }
            return AppInfo(url: u, name: u.deletingPathExtension().lastPathComponent, bundleID: id, size: sizes[i], lastUsed: used, protected: apple)
        }.sorted { $0.size > $1.size }
    }

    private static let leftoverDirs = ["Application Support", "Caches", "Preferences", "Preferences/ByHost", "Saved Application State", "Logs",
                                       "HTTPStorages", "WebKit", "Containers", "Application Scripts", "Cookies", "LaunchAgents", "Group Containers"]
    private static let nameMatchDirs: Set<String> = ["Application Support", "Caches", "Logs"]

    /// Fichiers laissés dans la Bibliothèque par une application (réglages, caches, conteneurs).
    static func leftovers(for app: AppInfo) -> [JunkItem] {
        let id = app.bundleID.lowercased()
        let name = app.name.lowercased()
        guard id.split(separator: ".").count >= 2 else { return [] }
        var urls: [URL] = []
        for d in leftoverDirs {
            for u in FS.children(FS.h("Library/" + d)) {
                let n = u.lastPathComponent.lowercased()
                let hit = n == id || n.hasPrefix(id + ".")
                    || (nameMatchDirs.contains(d) && name.count >= 4 && n == name)
                    || (d == "Group Containers" && n.hasSuffix("." + id))
                if hit { urls.append(u) }
            }
        }
        let sizes = FS.sizes(urls)
        return urls.enumerated().map { JunkItem(url: $1, size: sizes[$0], selected: true) }.sorted { $0.size > $1.size }
    }

    /// Restes d'applications qui ne sont plus installées. Règle prudente : on ignore tout éditeur
    /// dont une appli est encore présente, et tout ce qui vient d'Apple.
    static func orphans() -> [JunkItem] {
        let installed = appURLs(["/Applications", FS.h("Applications").path, "/System/Applications", "/Applications/Setapp"]).map { bundleID($0).lowercased() }
        func vendor(_ s: String) -> String { s.split(separator: ".").prefix(2).joined(separator: ".") }
        let vendors = Set(installed.map(vendor))
        let pattern = try! NSRegularExpression(pattern: "^[a-z0-9-]+(\\.[a-z0-9_-]+){2,}$")
        var urls: [URL] = []
        for d in ["Application Support", "Caches", "Saved Application State", "HTTPStorages", "Containers", "WebKit"] {
            for u in FS.children(FS.h("Library/" + d)) {
                var n = u.lastPathComponent.lowercased()
                for ext in [".savedstate", ".binarycookies", ".plist"] where n.hasSuffix(ext) { n = String(n.dropLast(ext.count)) }
                guard pattern.firstMatch(in: n, range: NSRange(n.startIndex..., in: n)) != nil else { continue }
                if n.hasPrefix("com.apple.") || n.hasPrefix("group.") || vendors.contains(vendor(n)) { continue }
                if CleanEngine.handledElsewhere.contains(u.lastPathComponent) { continue }
                urls.append(u)
            }
        }
        let sizes = FS.sizes(urls)
        return urls.enumerated().filter { sizes[$0.offset] >= 1_000_000 }
            .map { JunkItem(url: $0.element, size: sizes[$0.offset], selected: false) }
            .sorted { $0.size > $1.size }
    }
}
