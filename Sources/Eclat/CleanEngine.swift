import Foundation

enum Safety { case sure, prudent }

struct JunkItem: Identifiable {
    let id = UUID()
    let url: URL
    let size: Int64
    var selected: Bool
    var note: String = ""
}

struct JunkCategory: Identifiable {
    let id: String
    let title: String
    let icon: String
    let detail: String
    let safety: Safety
    let mode: RemoveMode
    var items: [JunkItem] = []
    var denied = false

    var total: Int64 { items.reduce(0) { $0 + $1.size } }
    var selectedTotal: Int64 { items.filter { $0.selected }.reduce(0) { $0 + $1.size } }
    var allSelected: Bool { !items.isEmpty && items.allSatisfy { $0.selected } }
}

enum CleanEngine {
    /// Caches traités dans une catégorie dédiée (navigateurs, outils de dev) ou à ne pas toucher.
    static let handledElsewhere: Set<String> = [
        "Google", "Homebrew", "pip", "Yarn", "CocoaPods", "go-build", "ms-playwright", "BraveSoftware",
        "Firefox", "Mozilla", "Microsoft Edge", "company.thebrowser.Browser", "com.operasoftware.Opera",
        "com.vivaldi.Vivaldi", "CloudKit", "FamilyCircle", "GeoServices", "PassKit", "Eclat", "studio.liberum.eclat",
    ]

    private static func build(_ urls: [URL], selected: Bool, min: Int64 = 200_000, note: (URL) -> String = { _ in "" }) -> [JunkItem] {
        let sizes = FS.sizes(urls)
        var out: [JunkItem] = []
        for (i, u) in urls.enumerated() where sizes[i] >= min {
            let n = note(u)
            out.append(JunkItem(url: u, size: sizes[i], selected: selected && n.isEmpty, note: n))
        }
        return out.sorted { $0.size > $1.size }
    }

    private static func existing(_ rels: [String]) -> [URL] { rels.map(FS.h).filter(FS.exists) }

    static func scan(running: Set<String>, progress: @escaping (String) -> Void) -> [JunkCategory] {
        var cats: [JunkCategory] = []

        progress("Caches des applications")
        let cachesDir = FS.h("Library/Caches")
        var c = JunkCategory(id: "caches", title: "Caches des applications", icon: "shippingbox",
                             detail: "Fichiers temporaires que les applis recréent seules. Les applis ouvertes sont laissées de côté.",
                             safety: .sure, mode: .delete)
        let cacheURLs = FS.children(cachesDir).filter { u in
            let n = u.lastPathComponent
            return !n.hasPrefix("com.apple.") && !n.hasPrefix(".") && !handledElsewhere.contains(n)
        }
        c.items = build(cacheURLs, selected: true) { running.contains($0.lastPathComponent) ? "appli ouverte" : "" }
        cats.append(c)

        progress("Journaux")
        var logs = JunkCategory(id: "logs", title: "Journaux et rapports de plantage", icon: "doc.text",
                                detail: "Historique technique des applis. Utile seulement pour déboguer.",
                                safety: .sure, mode: .delete)
        logs.items = build(FS.children(FS.h("Library/Logs")).filter { !$0.lastPathComponent.hasPrefix("com.apple.") }, selected: true, min: 50_000)
        cats.append(logs)

        progress("Navigateurs")
        var br = JunkCategory(id: "browsers", title: "Caches des navigateurs", icon: "globe",
                              detail: "Pages et images gardées en mémoire. Mots de passe, favoris et sessions ne sont pas touchés.",
                              safety: .sure, mode: .delete)
        let safari = FS.h("Library/Caches/com.apple.Safari")
        br.denied = FS.denied(safari) || FS.denied(FS.h("Library/Containers/com.apple.Safari"))
        br.items = build(existing([
            "Library/Caches/Google/Chrome", "Library/Caches/com.apple.Safari", "Library/Caches/Firefox",
            "Library/Caches/Mozilla", "Library/Caches/BraveSoftware", "Library/Caches/Microsoft Edge",
            "Library/Caches/company.thebrowser.Browser", "Library/Caches/com.operasoftware.Opera", "Library/Caches/com.vivaldi.Vivaldi",
            "Library/Containers/com.apple.Safari/Data/Library/Caches",
        ]), selected: true)
        cats.append(br)

        progress("Xcode")
        var xc = JunkCategory(id: "xcode", title: "Xcode et simulateurs", icon: "hammer",
                              detail: "Produits de compilation et fichiers d'appareils. Xcode les reconstruit au prochain build.",
                              safety: .sure, mode: .delete)
        var xurls = FS.children(FS.h("Library/Developer/Xcode/DerivedData"))
        xurls += FS.children(FS.h("Library/Developer/Xcode/iOS DeviceSupport"))
        xurls += existing(["Library/Developer/CoreSimulator/Caches", "Library/Caches/com.apple.dt.Xcode"])
        xc.items = build(xurls, selected: true) { running.contains("com.apple.dt.Xcode") && $0.path.contains("DerivedData") ? "Xcode ouvert" : "" }
        cats.append(xc)

        progress("Outils de développement")
        var dev = JunkCategory(id: "dev", title: "Caches des outils de développement", icon: "terminal",
                               detail: "npm, Homebrew, pip, Yarn, Gradle, Cargo, Playwright. Retéléchargés à la demande.",
                               safety: .sure, mode: .delete)
        dev.items = build(existing([
            ".npm/_cacache", ".npm/_logs", "Library/Caches/Homebrew", "Library/Caches/pip", "Library/Caches/Yarn",
            "Library/Caches/CocoaPods", "Library/Caches/go-build", ".gradle/caches", ".cargo/registry/cache",
            ".bun/install/cache", ".cache/pip", ".cache/uv", ".cache/huggingface", ".cache/puppeteer",
            "Library/Caches/ms-playwright",
        ]), selected: true)
        for i in dev.items.indices where ["huggingface", "ms-playwright", "puppeteer"].contains(dev.items[i].url.lastPathComponent) {
            dev.items[i].selected = false
            dev.items[i].note = "gros retéléchargement"
        }
        cats.append(dev)

        progress("Installeurs")
        var inst = JunkCategory(id: "installers", title: "Installeurs déjà téléchargés", icon: "arrow.down.circle",
                                detail: "Fichiers dmg, pkg, iso et xip dans Téléchargements et Bureau.",
                                safety: .prudent, mode: .trash)
        let exts: Set<String> = ["dmg", "pkg", "iso", "xip"]
        let instURLs = (FS.children(FS.h("Downloads")) + FS.children(FS.h("Desktop"))).filter { exts.contains($0.pathExtension.lowercased()) }
        inst.denied = FS.denied(FS.h("Downloads"))
        inst.items = build(instURLs, selected: false, min: 1_000_000)
        cats.append(inst)

        progress("Sauvegardes iPhone")
        var ios = JunkCategory(id: "ios", title: "Sauvegardes iPhone et iPad", icon: "iphone",
                               detail: "Sauvegardes locales d'appareils. Vérifie qu'iCloud ou une autre copie existe avant de supprimer.",
                               safety: .prudent, mode: .trash)
        let backup = FS.h("Library/Application Support/MobileSync/Backup")
        ios.denied = FS.denied(backup)
        ios.items = build(FS.children(backup), selected: false)
        cats.append(ios)

        progress("Pièces jointes Mail")
        var mail = JunkCategory(id: "mail", title: "Pièces jointes ouvertes dans Mail", icon: "envelope",
                                detail: "Copies locales des pièces jointes consultées. Les originaux restent dans tes messages.",
                                safety: .prudent, mode: .trash)
        let mailDir = FS.h("Library/Containers/com.apple.mail/Data/Library/Mail Downloads")
        mail.denied = FS.denied(FS.h("Library/Containers/com.apple.mail"))
        mail.items = build(FS.children(mailDir), selected: false, min: 100_000)
        cats.append(mail)

        progress("Corbeille")
        var trash = JunkCategory(id: "trash", title: "Corbeille", icon: "trash",
                                 detail: "Vider la corbeille libère vraiment l'espace. Action définitive.",
                                 safety: .prudent, mode: .delete)
        trash.denied = FS.denied(FS.h(".Trash"))
        trash.items = build(FS.children(FS.h(".Trash")), selected: false, min: 0)
        cats.append(trash)

        return cats
    }
}
