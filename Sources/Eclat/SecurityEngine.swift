import Foundation

enum SecStatus: Int { case ok, warn, bad, unknown }

struct SecCheck: Identifiable {
    let id: String
    let title: String
    let status: SecStatus
    let detail: String
    let advice: String
    var pane: String? = nil
    var weight = 10
}

enum SecurityEngine {
    private static func defaultsRead(_ domain: String, _ key: String) -> String? {
        let r = Shell.run("/usr/bin/defaults", ["read", domain, key], timeout: 5)
        return r.code == 0 ? r.out.trimmingCharacters(in: .whitespacesAndNewlines) : nil
    }

    private static func portOpen(_ port: Int) -> Bool {
        Shell.run("/usr/bin/nc", ["-z", "-G", "1", "127.0.0.1", String(port)], timeout: 4).code == 0
    }

    static func checks() -> [SecCheck] {
        var out: [SecCheck] = []

        let fv = Shell.run("/usr/bin/fdesetup", ["status"]).out
        out.append(SecCheck(id: "filevault", title: "Chiffrement du disque (FileVault)",
                            status: fv.contains("is On") ? .ok : fv.contains("is Off") ? .bad : .unknown,
                            detail: fv.contains("is On") ? "Activé : tes données sont illisibles sans ton mot de passe." : "Désactivé : un voleur peut lire ton disque.",
                            advice: "Active FileVault pour protéger tes données en cas de vol.", pane: Pane.fileVault, weight: 20))

        let fw = Shell.run("/usr/libexec/ApplicationFirewall/socketfilterfw", ["--getglobalstate"]).out
        let fwOn = fw.contains("enabled") || fw.contains("State = 1") || fw.contains("State = 2")
        out.append(SecCheck(id: "firewall", title: "Pare-feu",
                            status: fw.isEmpty ? .unknown : fwOn ? .ok : .warn,
                            detail: fwOn ? "Activé : les connexions entrantes non voulues sont bloquées." : "Désactivé : les applis peuvent recevoir des connexions entrantes.",
                            advice: "Active le pare-feu, surtout sur les Wi-Fi publics.", pane: Pane.firewall, weight: 15))

        let gk = Shell.run("/usr/sbin/spctl", ["--status"]).out
        out.append(SecCheck(id: "gatekeeper", title: "Contrôle des applis (Gatekeeper)",
                            status: gk.contains("enabled") ? .ok : gk.contains("disabled") ? .bad : .unknown,
                            detail: gk.contains("enabled") ? "Activé : macOS vérifie les applis avant leur premier lancement." : "Désactivé : n'importe quelle appli peut se lancer sans contrôle.",
                            advice: "Réactive Gatekeeper dans Confidentialité et sécurité.", pane: Pane.security, weight: 15))

        let sip = Shell.run("/usr/bin/csrutil", ["status"]).out
        out.append(SecCheck(id: "sip", title: "Protection de l'intégrité du système (SIP)",
                            status: sip.contains("enabled") ? .ok : sip.contains("disabled") ? .bad : .unknown,
                            detail: sip.contains("enabled") ? "Activée : les fichiers système sont verrouillés." : "Désactivée : le système peut être modifié par un logiciel malveillant.",
                            advice: "Se réactive depuis le mode de récupération avec la commande csrutil enable.", weight: 15))

        let lock = Shell.run("/usr/sbin/sysadminctl", ["-screenLock", "status"]).out
        var lockStatus = SecStatus.unknown, lockDetail = "État illisible."
        if lock.contains("immediate") { lockStatus = .ok; lockDetail = "Mot de passe demandé immédiatement après la veille." }
        else if lock.contains("is off") { lockStatus = .bad; lockDetail = "Aucun mot de passe demandé au réveil." }
        else if let m = lock.range(of: "is (\\d+) seconds", options: .regularExpression) {
            let secs = Int(lock[m].split(separator: " ")[1]) ?? 0
            lockStatus = secs <= 60 ? .ok : .warn
            lockDetail = "Mot de passe demandé \(secs) secondes après la veille."
        }
        out.append(SecCheck(id: "lock", title: "Verrouillage de l'écran", status: lockStatus, detail: lockDetail,
                            advice: "Règle la demande de mot de passe sur « immédiatement ».", pane: Pane.lockScreen, weight: 10))

        let auto = defaultsRead("/Library/Preferences/com.apple.loginwindow", "autoLoginUser")
        out.append(SecCheck(id: "autologin", title: "Ouverture de session automatique",
                            status: auto == nil ? .ok : .bad,
                            detail: auto == nil ? "Désactivée : il faut un mot de passe au démarrage." : "Activée : le Mac s'ouvre sans mot de passe.",
                            advice: "Désactive l'ouverture automatique dans Utilisateurs et groupes.", pane: Pane.users, weight: 10))

        let guest = defaultsRead("/Library/Preferences/com.apple.loginwindow", "GuestEnabled")
        out.append(SecCheck(id: "guest", title: "Compte invité",
                            status: guest == "1" ? .warn : .ok,
                            detail: guest == "1" ? "Activé : quelqu'un peut utiliser le Mac sans compte." : "Désactivé.",
                            advice: "Désactive le compte invité si tu ne t'en sers pas.", pane: Pane.users, weight: 5))

        let autoCheck = defaultsRead("/Library/Preferences/com.apple.SoftwareUpdate", "AutomaticCheckEnabled")
        let critical = defaultsRead("/Library/Preferences/com.apple.SoftwareUpdate", "CriticalUpdateInstall")
        let updOK = autoCheck != "0" && critical != "0"
        out.append(SecCheck(id: "autoupdate", title: "Mises à jour de sécurité automatiques",
                            status: updOK ? .ok : .warn,
                            detail: updOK ? "Activées : les correctifs de sécurité s'installent seuls." : "Désactivées en partie : les correctifs peuvent tarder.",
                            advice: "Active la recherche et l'installation automatiques des correctifs.", pane: Pane.updates, weight: 10))

        for (port, id, name) in [(22, "ssh", "Session à distance (SSH)"), (5900, "vnc", "Partage d'écran"), (445, "smb", "Partage de fichiers")] {
            let open = portOpen(port)
            out.append(SecCheck(id: id, title: name, status: open ? .warn : .ok,
                                detail: open ? "Activé : ce Mac accepte des connexions sur le port \(port)." : "Désactivé.",
                                advice: "Coupe ce partage si tu ne l'utilises pas.", pane: Pane.sharing, weight: 5))
        }

        if let xp = defaultsRead("/Library/Apple/System/Library/CoreServices/XProtect.bundle/Contents/Info", "CFBundleShortVersionString") {
            out.append(SecCheck(id: "xprotect", title: "Antimalware intégré (XProtect)", status: .ok,
                                detail: "Définitions version \(xp), mises à jour par Apple.", advice: "", weight: 0))
        }
        return out
    }

    static func pendingUpdates() -> SecCheck {
        let r = Shell.run("/usr/sbin/softwareupdate", ["-l"], timeout: 90)
        let labels = r.out.split(separator: "\n").filter { $0.contains("* Label:") }.map { $0.replacingOccurrences(of: "* Label:", with: "").trimmingCharacters(in: .whitespaces) }
        if r.out.contains("No new software available") {
            return SecCheck(id: "updates", title: "Mises à jour en attente", status: .ok, detail: "macOS est à jour.", advice: "", pane: Pane.updates, weight: 10)
        }
        if labels.isEmpty {
            return SecCheck(id: "updates", title: "Mises à jour en attente", status: .unknown, detail: "Vérification impossible (pas de réseau ou délai dépassé).", advice: "Ouvre Mise à jour de logiciels pour vérifier.", pane: Pane.updates, weight: 0)
        }
        return SecCheck(id: "updates", title: "Mises à jour en attente", status: .warn, detail: labels.joined(separator: ", "),
                        advice: "Installe les mises à jour : elles corrigent des failles.", pane: Pane.updates, weight: 10)
    }

    static func score(_ checks: [SecCheck]) -> Int {
        let known = checks.filter { $0.status != .unknown && $0.weight > 0 }
        let total = known.reduce(0) { $0 + $1.weight }
        guard total > 0 else { return 0 }
        let got = known.reduce(0.0) { $0 + Double($1.weight) * ($1.status == .ok ? 1 : $1.status == .warn ? 0.4 : 0) }
        return Int((got / Double(total) * 100).rounded())
    }
}

// MARK: - Éléments lancés au démarrage

struct LaunchItem: Identifiable {
    var id: String { plist.path }
    let plist: URL
    let label: String
    let program: String
    let scope: String
    let exists: Bool
    let signer: String
    let runAtLoad: Bool
    var userOwned: Bool { plist.path.hasPrefix(FS.home.path) }
    var suspicious: Bool { !exists || signer == "non signé" }
}

enum StartupEngine {
    static func signer(of path: String) -> String {
        let r = Shell.run("/usr/bin/codesign", ["-dv", "--verbose=2", path], timeout: 8)
        if r.out.contains("not signed") || r.code != 0 { return "non signé" }
        let lines = r.out.split(separator: "\n")
        if let a = lines.first(where: { $0.hasPrefix("Authority=") }) {
            let v = a.dropFirst("Authority=".count)
            if v == "Software Signing" { return "Apple" }
            return v.replacingOccurrences(of: "Developer ID Application: ", with: "")
        }
        if r.out.contains("Signature=adhoc") { return "signature locale" }
        return "signé"
    }

    static func scan() -> [LaunchItem] {
        let sources: [(URL, String)] = [
            (FS.h("Library/LaunchAgents"), "Ton compte"),
            (URL(fileURLWithPath: "/Library/LaunchAgents"), "Tous les comptes"),
            (URL(fileURLWithPath: "/Library/LaunchDaemons"), "Système (arrière-plan)"),
        ]
        var raw: [(URL, String, String, String, Bool)] = []
        for (dir, scope) in sources {
            for u in FS.children(dir) where u.pathExtension == "plist" {
                guard let data = try? Data(contentsOf: u),
                      let d = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any] else { continue }
                let label = d["Label"] as? String ?? u.deletingPathExtension().lastPathComponent
                let prog = d["Program"] as? String ?? (d["ProgramArguments"] as? [String])?.first ?? ""
                raw.append((u, label, prog, scope, d["RunAtLoad"] as? Bool ?? false))
            }
        }
        var items = [LaunchItem?](repeating: nil, count: raw.count)
        let lock = NSLock()
        DispatchQueue.concurrentPerform(iterations: raw.count) { i in
            let r = raw[i]
            let exists = !r.2.isEmpty && FS.fm.fileExists(atPath: r.2)
            let s = exists ? signer(of: r.2) : "introuvable"
            let item = LaunchItem(plist: r.0, label: r.1, program: r.2, scope: r.3, exists: exists, signer: s, runAtLoad: r.4)
            lock.lock(); items[i] = item; lock.unlock()
        }
        return items.compactMap { $0 }.sorted { ($0.suspicious ? 0 : 1, $0.label) < ($1.suspicious ? 0 : 1, $1.label) }
    }
}

// MARK: - Signature des applications installées

struct AppSignature: Identifiable {
    var id: String { url.path }
    let url: URL
    let accepted: Bool
    let source: String
}

enum SignatureEngine {
    static func scan() -> [AppSignature] {
        let urls = AppsEngine.appURLs(["/Applications", FS.h("Applications").path])
        var out = [AppSignature?](repeating: nil, count: urls.count)
        let lock = NSLock()
        DispatchQueue.concurrentPerform(iterations: urls.count) { i in
            let r = Shell.run("/usr/sbin/spctl", ["-a", "-t", "exec", "-vv", urls[i].path], timeout: 30)
            let src = r.out.split(separator: "\n").first { $0.hasPrefix("source=") }.map { String($0.dropFirst(7)) } ?? "inconnue"
            let sig = AppSignature(url: urls[i], accepted: r.out.contains("accepted"), source: src)
            lock.lock(); out[i] = sig; lock.unlock()
        }
        return out.compactMap { $0 }.sorted { (!$0.accepted ? 0 : 1, $0.url.lastPathComponent) < (!$1.accepted ? 0 : 1, $1.url.lastPathComponent) }
    }
}
