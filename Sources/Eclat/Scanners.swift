import Foundation
import CryptoKit

// MARK: - Gros fichiers

struct BigFile: Identifiable {
    let id = UUID()
    let url: URL
    let size: Int64
    let modified: Date?
    var selected = false
}

final class CancelFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var v = false
    var cancelled: Bool { lock.lock(); defer { lock.unlock() }; return v }
    func cancel() { lock.lock(); v = true; lock.unlock() }
}

enum BigFileScanner {
    static func scan(root: URL, minSize: Int64, includeLibrary: Bool, cancel: CancelFlag, progress: @escaping (Int) -> Void) -> [BigFile] {
        let keys: [URLResourceKey] = [.isRegularFileKey, .isDirectoryKey, .isPackageKey, .totalFileAllocatedSizeKey, .contentModificationDateKey, .isSymbolicLinkKey]
        guard let e = FS.fm.enumerator(at: root, includingPropertiesForKeys: keys, options: [.skipsPackageDescendants], errorHandler: { _, _ in true }) else { return [] }
        var out: [BigFile] = []
        var seen = 0
        let lib = FS.h("Library").path, trash = FS.h(".Trash").path
        for case let u as URL in e {
            if cancel.cancelled { break }
            seen += 1
            if seen % 5000 == 0 { progress(seen) }
            guard let v = try? u.resourceValues(forKeys: Set(keys)), v.isSymbolicLink != true else { continue }
            if v.isDirectory == true {
                if u.path == trash || (!includeLibrary && u.path == lib) { e.skipDescendants(); continue }
                if Remover.isProtectedLibrary(u) { e.skipDescendants(); continue }
                if v.isPackage == true {
                    let s = FS.size(u)
                    if s >= minSize { out.append(BigFile(url: u, size: s, modified: v.contentModificationDate)) }
                }
                continue
            }
            let s = Int64(v.totalFileAllocatedSize ?? 0)
            if s >= minSize { out.append(BigFile(url: u, size: s, modified: v.contentModificationDate)) }
        }
        return Array(out.sorted { $0.size > $1.size }.prefix(500))
    }
}

// MARK: - Explorateur d'espace

struct DiskNode: Identifiable {
    var id: String { url.path }
    let url: URL
    let size: Int64
    let isDir: Bool
}

enum DiskExplorer {
    static func children(of dir: URL) -> [DiskNode] {
        let urls = FS.children(dir)
        let sizes = FS.sizes(urls)
        return urls.enumerated().map { DiskNode(url: $1, size: sizes[$0], isDir: FS.isDir($1)) }
            .filter { $0.size > 0 }
            .sorted { $0.size > $1.size }
    }
}

// MARK: - Projets de développement (dépendances et produits de build régénérables)

struct DevArtifact: Identifiable {
    let id = UUID()
    let url: URL
    let kind: String
    let size: Int64
    let projectModified: Date?
    var selected: Bool
    var project: URL { url.deletingLastPathComponent() }
}

enum DevPurge {
    static var defaultRoots: [URL] {
        ["Desktop", "Documents", "Developer", "Projects", "dev", "GitHub", "Code", "Sites"].map(FS.h).filter(FS.isDir)
    }

    private static func kind(_ name: String, in dir: URL) -> String? {
        func sib(_ f: String) -> Bool { FS.exists(dir.appendingPathComponent(f)) }
        switch name {
        case "node_modules": return "Dépendances Node"
        case ".next", ".nuxt", ".turbo", ".parcel-cache", ".svelte-kit", ".astro": return sib("package.json") ? "Build web" : nil
        case "target": return sib("Cargo.toml") ? "Build Rust" : nil
        case ".build": return sib("Package.swift") ? "Build Swift" : nil
        case "Pods": return sib("Podfile") ? "CocoaPods" : nil
        case ".venv", "venv": return FS.exists(dir.appendingPathComponent(name).appendingPathComponent("pyvenv.cfg")) ? "Environnement Python" : nil
        case "DerivedData": return "Build Xcode"
        default: return nil
        }
    }

    private static func projectDate(_ dir: URL) -> Date? {
        FS.children(dir).filter { !["node_modules", ".build", "target", "Pods", ".venv", "venv", ".next", ".DS_Store"].contains($0.lastPathComponent) }
            .compactMap(FS.modDate).max()
    }

    static func scan(roots: [URL], cancel: CancelFlag) -> [DevArtifact] {
        var found: [(URL, String)] = []
        func walk(_ dir: URL, _ depth: Int) {
            if depth > 7 || cancel.cancelled { return }
            for u in FS.children(dir) {
                guard let v = try? u.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey, .isPackageKey]),
                      v.isDirectory == true, v.isSymbolicLink != true, v.isPackage != true else { continue }
                let name = u.lastPathComponent
                if let k = kind(name, in: dir) { found.append((u, k)); continue }
                if name.hasPrefix(".") || name == "Library" { continue }
                walk(u, depth + 1)
            }
        }
        for r in roots { walk(r, 0) }
        let sizes = FS.sizes(found.map { $0.0 })
        let limit = Date().addingTimeInterval(-30 * 86400)
        var out: [DevArtifact] = []
        for (i, f) in found.enumerated() where sizes[i] >= 5_000_000 {
            let d = projectDate(f.0.deletingLastPathComponent())
            out.append(DevArtifact(url: f.0, kind: f.1, size: sizes[i], projectModified: d, selected: (d ?? Date()) < limit))
        }
        return out.sorted { $0.size > $1.size }
    }
}

// MARK: - Doublons

struct DupFile: Identifiable {
    let id = UUID()
    let url: URL
    let modified: Date?
    var selected: Bool
}

struct DupGroup: Identifiable {
    let id = UUID()
    let size: Int64
    var files: [DupFile]
    var wasted: Int64 { size * Int64(max(0, files.count - 1)) }
}

enum DupScanner {
    private static func hash(_ url: URL, limit: Int?) -> String? {
        guard let h = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? h.close() }
        var hasher = SHA256()
        var read = 0
        while true {
            let chunk = (try? h.read(upToCount: 1 << 20)) ?? nil
            guard let chunk, !chunk.isEmpty else { break }
            hasher.update(data: chunk)
            read += chunk.count
            if let limit, read >= limit { break }
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    static func scan(roots: [URL], minSize: Int64, cancel: CancelFlag, progress: @escaping (String) -> Void) -> [DupGroup] {
        let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey, .isSymbolicLinkKey]
        var bySize: [Int64: [URL]] = [:]
        var inodes = Set<UInt64>()
        progress("Inventaire des fichiers")
        for root in roots {
            guard let e = FS.fm.enumerator(at: root, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles, .skipsPackageDescendants], errorHandler: { _, _ in true }) else { continue }
            for case let u as URL in e {
                if cancel.cancelled { return [] }
                if u.lastPathComponent == "node_modules" || u.path == FS.h("Library").path { e.skipDescendants(); continue }
                guard let v = try? u.resourceValues(forKeys: Set(keys)), v.isRegularFile == true, v.isSymbolicLink != true,
                      let s = v.fileSize, Int64(s) >= minSize else { continue }
                if let ino = (try? FS.fm.attributesOfItem(atPath: u.path))?[.systemFileNumber] as? UInt64, !inodes.insert(ino).inserted { continue }
                bySize[Int64(s), default: []].append(u)
            }
        }
        let candidates = bySize.filter { $0.value.count > 1 }
        var groups: [DupGroup] = []
        var done = 0
        for (size, urls) in candidates {
            if cancel.cancelled { return [] }
            done += 1
            progress("Comparaison \(done) sur \(candidates.count)")
            var quick: [String: [URL]] = [:]
            for u in urls { if let h = hash(u, limit: 1 << 20) { quick[h, default: []].append(u) } }
            for (_, same) in quick where same.count > 1 {
                var full: [String: [URL]] = [:]
                if size <= 1 << 20 { full["q"] = same } else {
                    for u in same { if let h = hash(u, limit: nil) { full[h, default: []].append(u) } }
                }
                for (_, twins) in full where twins.count > 1 {
                    let sorted = twins.map { ($0, FS.modDate($0)) }.sorted { ($0.1 ?? .distantPast) < ($1.1 ?? .distantPast) }
                    let files = sorted.enumerated().map { DupFile(url: $1.0, modified: $1.1, selected: $0 > 0) }
                    groups.append(DupGroup(size: size, files: files))
                }
            }
        }
        return groups.sorted { $0.wasted > $1.wasted }
    }
}
