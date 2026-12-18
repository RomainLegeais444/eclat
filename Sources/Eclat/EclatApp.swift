import SwiftUI
import AppKit


struct EclatApp: App {
    @StateObject private var store = Store.shared

    var body: some Scene {
        Window("Éclat", id: "main") {
            RootView()
                .frame(minWidth: 980, minHeight: 640)
                .tint(Theme.accent)
        }
        .defaultSize(width: 1120, height: 740)

        MenuBarExtra {
            MenuPanel(stats: store.stats)
        } label: {
            MenuLabel(stats: store.stats)
        }
        .menuBarExtraStyle(.window)
    }
}

struct MenuLabel: View {
    @ObservedObject var stats: SystemStats
    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "sparkle")
            Text("\(Int(stats.cpu * 100)) %").monospacedDigit()
        }
    }
}

struct MenuPanel: View {
    @ObservedObject var stats: SystemStats
    @Environment(\.openWindow) private var openWindow
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Éclat").font(.headline)
            meter("Processeur", stats.cpu, "\(Int(stats.cpu * 100)) %")
            meter("Mémoire", stats.memRatio, "\(FS.fmtMem(stats.memUsed)) sur \(FS.fmtMem(stats.memTotal))")
            meter("Disque", stats.diskUsedRatio, "\(FS.fmt(stats.diskFree)) libres")
            Divider()
            HStack {
                Button("Ouvrir Éclat") { open(.dashboard) }
                Button("Nettoyer") { open(.clean) }
                Spacer()
                Button("Quitter") { NSApp.terminate(nil) }
            }
        }.padding(14).frame(width: 300)
    }

    private func open(_ s: Section) {
        Store.shared.section = s
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
    }

    private func meter(_ name: String, _ ratio: Double, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack { Text(name); Spacer(); Text(value).foregroundStyle(.secondary).monospacedDigit() }.font(.callout)
            SizeBar(ratio: ratio, color: ratio > 0.9 ? Theme.bad : ratio > 0.75 ? Theme.warn : Theme.accent)
        }
    }
}

struct RootView: View {
    @ObservedObject var store = Store.shared
    var body: some View {
        NavigationSplitView {
            List(selection: Binding(get: { store.section }, set: { if let s = $0 { store.section = s } })) {
                ForEach(Section.groups, id: \.0) { group in
                    SwiftUI.Section(group.0) {
                        ForEach(group.1) { s in
                            Label(s.rawValue, systemImage: s.icon).tag(s)
                        }
                    }
                }
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 200, ideal: 215, max: 260)
        } detail: {
            switch store.section {
            case .dashboard: DashboardView(store: store, clean: store.clean, sec: store.sec, big: store.big, stats: store.stats)
            case .assistant: AssistantView(ai: store.ai)
            case .clean: CleanView(vm: store.clean)
            case .big: BigFilesView(vm: store.big)
            case .explorer: ExplorerView()
            case .dup: DuplicatesView(vm: store.dup)
            case .dev: DevView(vm: store.dev)
            case .apps: AppsView(vm: store.apps)
            case .startup: StartupView(vm: store.sec)
            case .security: SecurityView(vm: store.sec)
            case .monitor: MonitorView(stats: store.stats)
            case .maintenance: MaintenanceView()
            case .journal: JournalView()
            }
        }
    }
}

// MARK: - Tableau de bord

struct DashboardView: View {
    @ObservedObject var store: Store
    @ObservedObject var clean: CleanVM
    @ObservedObject var sec: SecurityVM
    @ObservedObject var big: BigVM
    @ObservedObject var stats: SystemStats
    @State private var advice = ""
    @State private var advising = false

    var body: some View {
        Page(title: "Tableau de bord", subtitle: "Une analyse, puis tu décides quoi nettoyer. Rien n'est supprimé sans ton accord.") {
            Button { Task { await store.fullScan() } } label: {
                Label(store.fullScanRunning ? "Analyse en cours" : "Analyse complète", systemImage: "sparkle.magnifyingglass")
            }
            .buttonStyle(.borderedProminent).controlSize(.large).disabled(store.fullScanRunning)
        } content: {
            ScrollView {
                VStack(spacing: 14) {
                    FullDiskBanner()
                    HStack(alignment: .top, spacing: 14) {
                        Card {
                            HStack(spacing: 18) {
                                ZStack {
                                    Circle().stroke(Color.primary.opacity(0.08), lineWidth: 12)
                                    Circle().trim(from: 0, to: stats.diskUsedRatio)
                                        .stroke(stats.diskUsedRatio > 0.9 ? Theme.bad : Theme.accent, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                                        .rotationEffect(.degrees(-90))
                                    VStack(spacing: 0) {
                                        Text("\(Int(stats.diskUsedRatio * 100)) %").font(.system(size: 24, weight: .semibold)).monospacedDigit()
                                        Text("occupé").font(.caption).foregroundStyle(.secondary)
                                    }
                                }.frame(width: 112, height: 112)
                                VStack(alignment: .leading, spacing: 6) {
                                    Text("Disque principal").font(.headline)
                                    Text("\(FS.fmt(stats.diskFree)) libres sur \(FS.fmt(stats.diskTotal))").foregroundStyle(.secondary)
                                    Text("Mémoire \(Int(stats.memRatio * 100)) %, processeur \(Int(stats.cpu * 100)) %").font(.callout).foregroundStyle(.secondary)
                                    Text("Allumé depuis \(stats.uptime)").font(.callout).foregroundStyle(.secondary)
                                }
                            }
                        }
                        VStack(spacing: 14) {
                            tile("À nettoyer", clean.scanned ? FS.fmt(clean.selectedTotal) : "à analyser", "wand.and.stars", Theme.accent, .clean)
                            tile("Sécurité", sec.scanned ? "\(sec.score) sur 100" : "à analyser", "lock.shield",
                                 !sec.scanned ? .secondary : sec.score >= 85 ? Theme.accent : sec.score >= 60 ? Theme.warn : Theme.bad, .security)
                        }
                        VStack(spacing: 14) {
                            tile("Gros fichiers", big.scanned ? "\(big.files.count) trouvés" : "à analyser", "doc.badge.arrow.up", Theme.accent, .big)
                            tile("Démarrage", sec.startupScanned ? "\(sec.suspicious.count) à vérifier" : "à analyser", "power",
                                 sec.suspicious.isEmpty ? Theme.accent : Theme.warn, .startup)
                        }
                    }
                    Card {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Label("Diagnostic de l'IA locale", systemImage: "sparkles").font(.headline)
                                Spacer()
                                Button(advising ? "Réflexion en cours" : "Générer le diagnostic") { Task { await diagnose() } }
                                    .disabled(advising || store.fullScanRunning)
                            }
                            if advice.isEmpty {
                                Text("Lance l'analyse complète, puis demande à l'IA un plan d'action classé par gain. Le modèle tourne sur ce Mac : aucune donnée ne sort.")
                                    .font(.callout).foregroundStyle(.secondary)
                            } else {
                                Text(advice).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    if sec.scanned && !sec.issues.isEmpty {
                        Card {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Points de sécurité à traiter").font(.headline)
                                ForEach(sec.issues) { c in
                                    HStack {
                                        Circle().fill(Theme.color(c.status)).frame(width: 8, height: 8)
                                        Text(c.title)
                                        Spacer()
                                        Text(c.detail).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                                    }
                                }
                            }
                        }
                    }
                }.padding(24)
            }
        }
    }

    private func tile(_ title: String, _ value: String, _ icon: String, _ color: Color, _ target: Section) -> some View {
        Button { store.section = target } label: {
            Card(padding: 14) {
                HStack(spacing: 12) {
                    Image(systemName: icon).font(.title2).foregroundStyle(color).frame(width: 30)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).font(.callout).foregroundStyle(.secondary)
                        Text(value).font(.title3.weight(.semibold)).monospacedDigit()
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                }
            }
        }.buttonStyle(.plain)
    }

    private func diagnose() async {
        advising = true
        advice = ""
        let prompt = "État de ce Mac :\n\(store.summary())\n\nDonne un plan d'action de 3 à 5 étapes numérotées, classées du plus gros gain au plus petit. Pour chaque étape : l'action, le gain attendu, et l'écran d'Éclat à ouvrir (Nettoyage, Gros fichiers, Doublons, Projets de dev, Applications, Démarrage, Sécurité). Termine par une phrase sur l'état général."
        _ = await store.ai.ask(prompt) { advice = $0 }
        advising = false
    }
}

// MARK: - Nettoyage

struct CleanView: View {
    @ObservedObject var vm: CleanVM
    @State private var expanded: Set<String> = []
    @State private var confirm = false

    var body: some View {
        Page(title: "Nettoyage", subtitle: "Caches, journaux et fichiers temporaires. Les catégories prudentes ne sont jamais cochées d'office.") {
            Button { Task { await vm.scan() } } label: { Label(vm.scanned ? "Relancer l'analyse" : "Analyser", systemImage: "arrow.clockwise") }
                .controlSize(.large).disabled(vm.scanning)
        } content: {
            if vm.scanning { Busy(text: vm.status.isEmpty ? "Analyse en cours" : vm.status) }
            else if !vm.scanned { EmptyHint(icon: "wand.and.stars", title: "Prêt à analyser", text: "L'analyse mesure ce qui peut partir sans risque. Tu verras la liste complète avant toute suppression.") }
            else {
                VStack(spacing: 0) {
                    ScrollView {
                        VStack(spacing: 10) {
                            FullDiskBanner()
                            if let r = vm.lastResult {
                                Card(padding: 12) {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Label("Nettoyage terminé : \(FS.fmt(r.freed)) libérés, \(r.count) élément(s) supprimé(s).", systemImage: "checkmark.circle.fill")
                                            .font(.headline).foregroundStyle(Theme.accent)
                                        if !r.errors.isEmpty {
                                            Text("\(r.errors.count) élément(s) refusé(s) par macOS, décoché(s) ci-dessous : \(r.errors.prefix(2).joined(separator: " ; "))")
                                                .font(.callout).foregroundStyle(Theme.warn).fixedSize(horizontal: false, vertical: true)
                                        }
                                    }
                                }
                            }
                            ForEach($vm.cats) { $cat in category($cat) }
                        }.padding(24)
                    }
                    ActionBar {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Sélection : \(FS.fmt(vm.selectedTotal))").font(.headline).monospacedDigit()
                            Text(vm.keptTotal > 0 ? "\(FS.fmt(vm.keptTotal)) laissés de côté exprès, à cocher si tu veux" : "rien d'autre à nettoyer").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button { confirm = true } label: { Label("Nettoyer", systemImage: "wand.and.stars").padding(.horizontal, 10) }
                            .buttonStyle(.borderedProminent).controlSize(.large).disabled(vm.selectedTotal == 0)
                    }
                }
                .confirmationDialog("Nettoyer \(FS.fmt(vm.selectedTotal)) ?", isPresented: $confirm) {
                    Button("Nettoyer maintenant", role: .destructive) { Task { await vm.clean() } }
                    Button("Annuler", role: .cancel) {}
                } message: {
                    Text("\(FS.fmt(vm.definitiveTotal)) seront supprimés définitivement (caches et journaux, recréés par les applis). Le reste part à la corbeille. Tout est noté dans le Journal.")
                }
            }
        }
    }

    private func category(_ cat: Binding<JunkCategory>) -> some View {
        let c = cat.wrappedValue
        let open = expanded.contains(c.id)
        return Card(padding: 12) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 12) {
                    Toggle("", isOn: Binding(get: { c.allSelected }, set: { v in
                        for i in cat.wrappedValue.items.indices where cat.wrappedValue.items[i].note.isEmpty || !v { cat.wrappedValue.items[i].selected = v }
                    })).labelsHidden().toggleStyle(.checkbox).disabled(c.items.isEmpty)
                    Image(systemName: c.icon).font(.title3).foregroundStyle(Theme.accent).frame(width: 26)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(c.title).font(.headline)
                            Badge(text: c.safety == .sure ? "Sans risque" : "À vérifier", color: c.safety == .sure ? Theme.accent : Theme.warn)
                            Badge(text: c.mode == .delete ? "Suppression définitive" : "Vers la corbeille")
                            if c.denied { Badge(text: "Accès refusé par macOS", color: Theme.bad) }
                        }
                        Text(c.detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(FS.fmt(c.total)).font(.headline).monospacedDigit()
                        Text("\(c.items.count) élément(s)").font(.caption).foregroundStyle(.secondary)
                    }
                    Button { if open { expanded.remove(c.id) } else { expanded.insert(c.id) } } label: {
                        Image(systemName: open ? "chevron.up" : "chevron.down")
                    }.buttonStyle(.borderless).disabled(c.items.isEmpty)
                }
                if open {
                    Divider()
                    ForEach(Array(c.items.indices.prefix(120)), id: \.self) { i in
                        FileRow(selected: cat.items[i].selected, url: c.items[i].url, size: c.items[i].size, badge: c.items[i].note)
                    }
                    if c.items.count > 120 { Text("\(c.items.count - 120) autres éléments plus petits, inclus dans la sélection.").font(.caption).foregroundStyle(.secondary) }
                }
            }
        }
    }
}
