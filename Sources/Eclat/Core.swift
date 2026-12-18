import Foundation
import AppKit

// MARK: - Commandes système

enum Shell {
    /// Lance une commande et rend sa sortie (stdout et stderr mêlés) et son code de retour.
    @discardableResult
    static func run(_ path: String, _ args: [String] = [], timeout: TimeInterval = 20) -> (out: String, code: Int32) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        p.standardInput = FileHandle.nullDevice
        do { try p.run() } catch { return ("", -1) }
        let killer = DispatchWorkItem { if p.isRunning { p.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: killer)
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        killer.cancel()
        return (String(data: data, encoding: .utf8) ?? "", p.terminationStatus)
    }
}

// MARK: - Fichiers

enum FS {
    static let fm = FileManager.default
    static let home = FileManager.default.homeDirectoryForCurrentUser

    static func h(_ rel: String) -> URL { home.appendingPathComponent(rel) }

    static func exists(_ u: URL) -> Bool { fm.fileExists(atPath: u.path) }

    static func isDir(_ u: URL) -> Bool {
        var d: ObjCBool = false
        return fm.fileExists(atPath: u.path, isDirectory: &d) && d.boolValue
    }

    static func children(_ u: URL) -> [URL] {
        (try? fm.contentsOfDirectory(at: u, includingPropertiesForKeys: nil, options: [])) ?? []
    }

    /// Vrai si le dossier existe mais que macOS en refuse la lecture (accès complet au disque manquant).
    static func denied(_ u: URL) -> Bool {
        guard isDir(u) else { return false }
        return (try? fm.contentsOfDirectory(atPath: u.path)) == nil
    }

    private static let sizeKeys: Set<URLResourceKey> = [.totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .isRegularFileKey, .isSymbolicLinkKey, .isDirectoryKey]

    /// Taille réellement occupée sur le disque, sans suivre les liens symboliques.
    static func size(_ url: URL) -> Int64 {
        guard let v = try? url.resourceValues(forKeys: sizeKeys) else { return 0 }
        if v.isSymbolicLink == true { return 0 }
        if v.isDirectory != true { return Int64(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? 0) }
        guard let e = fm.enumerator(at: url, includingPropertiesForKeys: Array(sizeKeys), options: [], errorHandler: { _, _ in true }) else { return 0 }
        var total: Int64 = 0
        for case let f as URL in e {
            if let fv = try? f.resourceValues(forKeys: sizeKeys), fv.isRegularFile == true {
                total += Int64(fv.totalFileAllocatedSize ?? fv.fileAllocatedSize ?? 0)
            }
        }
        return total
    }

    static func sizes(_ urls: [URL]) -> [Int64] {
        var out = [Int64](repeating: 0, count: urls.count)
        let lock = NSLock()
        DispatchQueue.concurrentPerform(iterations: urls.count) { i in
            let s = size(urls[i])
            lock.lock(); out[i] = s; lock.unlock()
        }
        return out
    }

    static func fmt(_ b: Int64) -> String { ByteCountFormatter.string(fromByteCount: b, countStyle: .file) }

    /// Mémoire vive : unités binaires, pour qu'un Mac de 8 Go affiche 8 Go et non 8,59 Go.
    static func fmtMem(_ b: Int64) -> String { ByteCountFormatter.string(fromByteCount: b, countStyle: .memory) }

    static func modDate(_ u: URL) -> Date? {
        (try? u.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
    }

    static func pretty(_ u: URL) -> String {
        let p = u.path
        return p.hasPrefix(home.path) ? "~" + p.dropFirst(home.path.count) : p
    }

    static func reveal(_ u: URL) { NSWorkspace.shared.activateFileViewerSelecting([u]) }

    static func ago(_ d: Date?) -> String {
        guard let d else { return "date inconnue" }
        let f = RelativeDateTimeFormatter()
        f.locale = Locale(identifier: "fr_FR")
        f.unitsStyle = .full
        return f.localizedString(for: d, relativeTo: Date())
    }

    static var hasFullDiskAccess: Bool { !denied(h(".Trash")) && !denied(h("Library/Safari")) }
}

func openSettings(_ pane: String) {
    if let u = URL(string: "x-apple.systempreferences:" + pane) { NSWorkspace.shared.open(u) }
}

enum Pane {
    static let fullDisk = "com.apple.settings.PrivacySecurity.extension?Privacy_AllFiles"
    static let fileVault = "com.apple.settings.PrivacySecurity.extension?FileVault"
    static let security = "com.apple.settings.PrivacySecurity.extension?Security"
    static let firewall = "com.apple.Network-Settings.extension?Firewall"
    static let updates = "com.apple.Software-Update-Settings.extension"
    static let lockScreen = "com.apple.Lock-Screen-Settings.extension"
    static let sharing = "com.apple.Sharing-Settings.extension"
    static let loginItems = "com.apple.LoginItems-Settings.extension"
    static let users = "com.apple.Users-Groups-Settings.extension"
}

// MARK: - Journal des opérations

struct JournalEntry: Codable, Identifiable {
    var id = UUID()
    let date: Date
    let reason: String
    let path: String
    let size: Int64
    let mode: String
    let ok: Bool
}

final class Journal: ObservableObject {
    static let shared = Journal()
    @Published private(set) var entries: [JournalEntry] = []
    private let file: URL
    private let lock = NSLock()

    private init() {
        let dir = FS.h("Library/Application Support/Eclat")
        try? FS.fm.createDirectory(at: dir, withIntermediateDirectories: true)
        file = dir.appendingPathComponent("journal.jsonl")
        if let text = try? String(contentsOf: file, encoding: .utf8) {
            let dec = JSONDecoder()
            dec.dateDecodingStrategy = .iso8601
            entries = text.split(separator: "\n").suffix(3000).compactMap { try? dec.decode(JournalEntry.self, from: Data($0.utf8)) }
        }
    }

    func add(_ new: [JournalEntry]) {
        guard !new.isEmpty else { return }
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        let lines = new.compactMap { try? enc.encode($0) }.compactMap { String(data: $0, encoding: .utf8) }.joined(separator: "\n") + "\n"
        lock.lock()
        if let h = try? FileHandle(forWritingTo: file) {
            h.seekToEndOfFile(); h.write(Data(lines.utf8)); try? h.close()
        } else {
            try? lines.write(to: file, atomically: true, encoding: .utf8)
        }
        lock.unlock()
        DispatchQueue.main.async { self.entries.append(contentsOf: new) }
    }

    var totalFreed: Int64 { entries.filter { $0.ok }.reduce(0) { $0 + $1.size } }
}

// MARK: - Suppression (toujours journalisée, jamais hors périmètre)

enum RemoveMode: String { case trash = "corbeille", delete = "définitif" }

struct RemoveResult {
    var freed: Int64 = 0
    var count = 0
    var errors: [String] = []
    /// Éléments que macOS a refusé de supprimer : l'écran Nettoyage les décoche à la prochaine analyse.
    var failed: [URL] = []
}

enum Remover {
    /// Garde-fou : on ne touche qu'à ce qui est au moins deux niveaux sous le dossier personnel,
    /// ou à une application dans /Applications.
    /// Bibliothèques gérées par une appli (Photos, Musique, TV…) : jamais proposées, jamais supprimées,
    /// même si elles apparaissent comme un gros « fichier » dans le Finder.
    static let protectedExtensions: Set<String> = [
        "photoslibrary", "musiclibrary", "tvlibrary", "photoboothlibrary", "aplibrary",
        "migratedphotolibrary", "imovielibrary", "fcpbundle", "lrlibrary", "theater",
    ]

    static func isProtectedLibrary(_ url: URL) -> Bool {
        url.standardizedFileURL.pathComponents.contains { protectedExtensions.contains(($0 as NSString).pathExtension.lowercased()) }
    }

    static func allowed(_ url: URL) -> Bool {
        if isProtectedLibrary(url) { return false }
        let p = url.standardizedFileURL.path
        let home = FS.home.standardizedFileURL.path
        if p.hasPrefix(home + "/") {
            let depth = p.dropFirst(home.count + 1).split(separator: "/").count
            return depth >= 2
        }
        if p.hasPrefix("/Applications/") && p.hasSuffix(".app") { return true }
        return false
    }

    /// Suppression définitive. Certains outils (dotslash, par exemple) rangent leur cache dans des
    /// sous-dossiers en lecture seule : on rend alors l'arborescence modifiable par son propriétaire, puis on réessaie.
    static func erase(_ url: URL) throws {
        do {
            try FS.fm.removeItem(at: url)
        } catch {
            var dirs = [url]
            if let e = FS.fm.enumerator(at: url, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey], options: [], errorHandler: { _, _ in true }) {
                for case let f as URL in e {
                    let v = try? f.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
                    if v?.isDirectory == true && v?.isSymbolicLink != true { dirs.append(f) }
                }
            }
            for d in dirs { try? FS.fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: d.path) }
            try FS.fm.removeItem(at: url)
        }
    }

    static func remove(_ items: [(url: URL, size: Int64)], mode: RemoveMode, reason: String) -> RemoveResult {
        var res = RemoveResult()
        var log: [JournalEntry] = []
        for it in items {
            var ok = false
            var err = ""
            if !allowed(it.url) {
                err = "hors périmètre autorisé"
            } else {
                do {
                    switch mode {
                    case .trash: try FS.fm.trashItem(at: it.url, resultingItemURL: nil)
                    case .delete: try erase(it.url)
                    }
                    ok = true
                } catch { err = error.localizedDescription }
            }
            if ok { res.freed += it.size; res.count += 1 } else { res.errors.append("\(FS.pretty(it.url)) : \(err)"); res.failed.append(it.url) }
            log.append(JournalEntry(date: Date(), reason: reason, path: it.url.path, size: it.size, mode: mode.rawValue, ok: ok))
        }
        Journal.shared.add(log)
        return res
    }
}
