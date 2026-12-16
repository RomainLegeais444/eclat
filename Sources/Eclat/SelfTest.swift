import Foundation

@main
enum Launcher {
    static func main() {
        if CommandLine.arguments.contains("--selftest") { exit(SelfTest.run() ? 0 : 1) }
        EclatApp.main()
    }
}

/// Autotest en ligne de commande : `Eclat --selftest`. Ne touche qu'à son propre dossier temporaire.
enum SelfTest {
    static var failures = 0

    static func check(_ name: String, _ ok: Bool) {
        print((ok ? "OK    " : "ECHEC ") + name)
        if !ok { failures += 1 }
    }

    static func run() -> Bool {
        let fm = FS.fm
        let tmp = FS.h("Library/Caches/Eclat-selftest")
        try? fm.createDirectory(at: tmp.appendingPathComponent("sub"), withIntermediateDirectories: true)

        print("== Garde-fou de suppression")
        check("refuse le dossier personnel", !Remover.allowed(FS.home))
        check("refuse ~/Documents", !Remover.allowed(FS.h("Documents")))
        check("refuse ~/Library", !Remover.allowed(FS.h("Library")))
        check("refuse /System", !Remover.allowed(URL(fileURLWithPath: "/System/Library/x")))
        check("refuse une remontée par ..", !Remover.allowed(FS.h("Library/../..")))
        check("refuse /Applications hors .app", !Remover.allowed(URL(fileURLWithPath: "/Applications/Utilities")))
        check("accepte un cache", Remover.allowed(FS.h("Library/Caches/x")))
        check("accepte une appli", Remover.allowed(URL(fileURLWithPath: "/Applications/Foo.app")))

        print("== Mesure et suppression (dossier d'essai uniquement)")
        let big = Data(count: 3_000_000)
        let a = tmp.appendingPathComponent("a.bin"), b = tmp.appendingPathComponent("sub/b.bin"), c = tmp.appendingPathComponent("c.bin")
        try? big.write(to: a); try? big.write(to: b); try? Data(repeating: 7, count: 3_000_000).write(to: c)
        let s = FS.size(tmp)
        check("taille du dossier proche de 9 Mo (\(FS.fmt(s)))", s >= 8_500_000 && s < 10_000_000)
        let found = BigFileScanner.scan(root: tmp, minSize: 1_000_000, includeLibrary: true, cancel: CancelFlag()) { _ in }
        check("gros fichiers : 3 trouvés (\(found.count))", found.count == 3)
        let dups = DupScanner.scan(roots: [tmp], minSize: 1_000_000, cancel: CancelFlag()) { _ in }
        check("doublons : 1 groupe de 2 (\(dups.count) groupe)", dups.count == 1 && dups.first?.files.count == 2)
        let del = Remover.remove([(url: c, size: 3_000_000)], mode: .delete, reason: "Autotest")
        check("suppression définitive", del.count == 1 && !FS.exists(c))
        let tr = Remover.remove([(url: a, size: 3_000_000)], mode: .trash, reason: "Autotest")
        check("mise à la corbeille", tr.count == 1 && !FS.exists(a))
        let rest = Remover.remove([(url: tmp.appendingPathComponent("sub"), size: 3_000_000)], mode: .delete, reason: "Autotest")
        check("dossier d'essai vidé", rest.count == 1 && FS.children(tmp).isEmpty)

        print("== Analyses en lecture seule")
        let cats = CleanEngine.scan(running: []) { _ in }
        for cat in cats { print("   \(cat.title) : \(FS.fmt(cat.total)), \(cat.items.count) élément(s)\(cat.denied ? " [accès refusé]" : "")") }
        check("nettoyage : 9 catégories", cats.count == 9)
        let checks = SecurityEngine.checks()
        check("sécurité : contrôles lisibles", checks.filter { $0.status != .unknown }.count >= 8)
        print("   score : \(SecurityEngine.score(checks)) sur 100")
        let launch = StartupEngine.scan()
        print("   démarrage : \(launch.count) éléments, \(launch.filter { $0.suspicious }.count) à vérifier")
        let apps = AppsEngine.list()
        check("applications listées (\(apps.count))", !apps.isEmpty)
        if let app = apps.first(where: { !$0.protected }) {
            print("   \(app.name) : \(FS.fmt(app.size)), \(AppsEngine.leftovers(for: app).count) reste(s)")
        }
        let orphans = AppsEngine.orphans()
        print("   restes orphelins : \(orphans.count), \(FS.fmt(orphans.reduce(0) { $0 + $1.size }))")
        for o in orphans.prefix(6) { print("     \(o.url.lastPathComponent) \(FS.fmt(o.size))") }
        print(failures == 0 ? "RESULTAT : tout est vert" : "RESULTAT : \(failures) échec(s)")
        return failures == 0
    }
}
