import SwiftUI
import AppKit

enum Theme {
    static let accent = Color(red: 0.16, green: 0.72, blue: 0.56)
    static let warn = Color(red: 0.95, green: 0.62, blue: 0.14)
    static let bad = Color(red: 0.90, green: 0.30, blue: 0.28)
    static func color(_ s: SecStatus) -> Color {
        switch s { case .ok: return accent; case .warn: return warn; case .bad: return bad; case .unknown: return .secondary }
    }
}

struct Card<Content: View>: View {
    var padding: CGFloat = 16
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.primary.opacity(0.07)))
    }
}

struct Page<Trailing: View, Content: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder var trailing: Trailing
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.system(size: 24, weight: .semibold))
                    Text(subtitle).font(.callout).foregroundStyle(.secondary).lineLimit(2)
                }
                Spacer(minLength: 12)
                trailing
            }
            .padding(.horizontal, 24).padding(.top, 20).padding(.bottom, 14)
            Divider()
            content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

struct Badge: View {
    let text: String
    var color: Color = .secondary
    var body: some View {
        Text(text).font(.caption2.weight(.medium)).padding(.horizontal, 7).padding(.vertical, 2)
            .background(color.opacity(0.16), in: Capsule()).foregroundStyle(color)
    }
}

struct SizeBar: View {
    let ratio: Double
    var color: Color = Theme.accent
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.08))
                Capsule().fill(color).frame(width: max(3, g.size.width * min(1, max(0, ratio))))
            }
        }.frame(height: 5)
    }
}

struct FileIcon: View {
    let url: URL
    var size: CGFloat = 22
    var body: some View {
        Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: size, height: size)
    }
}

struct EmptyHint: View {
    let icon: String
    let title: String
    let text: String
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 38, weight: .light)).foregroundStyle(Theme.accent)
            Text(title).font(.title3.weight(.medium))
            Text(text).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 440)
        }.frame(maxWidth: .infinity, maxHeight: .infinity).padding(30)
    }
}

struct Busy: View {
    let text: String
    var body: some View {
        VStack(spacing: 12) { ProgressView(); Text(text).font(.callout).foregroundStyle(.secondary) }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Bouton « avis de l'IA » : explique un fichier ou dossier, en local.
struct ExplainButton: View {
    let url: URL
    let size: Int64
    @State private var open = false
    @State private var text = ""
    var body: some View {
        Button { open = true } label: { Image(systemName: "sparkles") }
            .buttonStyle(.borderless).help("Demander à l'IA ce que c'est")
            .popover(isPresented: $open, arrowEdge: .trailing) {
                VStack(alignment: .leading, spacing: 8) {
                    Label("Avis de l'IA locale", systemImage: "sparkles").font(.headline)
                    Text(FS.pretty(url)).font(.caption).foregroundStyle(.secondary).lineLimit(2).truncationMode(.middle)
                    if text.isEmpty { ProgressView().controlSize(.small) } else { Text(text).textSelection(.enabled).fixedSize(horizontal: false, vertical: true) }
                    Text("Avis indicatif, à recouper avant de supprimer.").font(.caption2).foregroundStyle(.tertiary)
                }
                .padding(14).frame(width: 360, alignment: .leading)
                .task {
                    guard text.isEmpty else { return }
                    for await t in await Store.shared.ai.explain(url: url, size: size) { text = t }
                }
            }
    }
}

struct RevealButton: View {
    let url: URL
    var body: some View {
        Button { FS.reveal(url) } label: { Image(systemName: "magnifyingglass") }
            .buttonStyle(.borderless).help("Afficher dans le Finder")
    }
}

/// Ligne de fichier sélectionnable, commune à plusieurs écrans.
struct FileRow: View {
    @Binding var selected: Bool
    let url: URL
    let size: Int64
    var subtitle: String = ""
    var badge: String = ""
    var body: some View {
        HStack(spacing: 10) {
            Toggle("", isOn: $selected).labelsHidden().toggleStyle(.checkbox)
            FileIcon(url: url)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(url.lastPathComponent).lineLimit(1).truncationMode(.middle)
                    if !badge.isEmpty { Badge(text: badge, color: Theme.warn) }
                }
                Text(subtitle.isEmpty ? FS.pretty(url.deletingLastPathComponent()) : subtitle)
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 8)
            Text(FS.fmt(size)).monospacedDigit().foregroundStyle(.secondary)
            ExplainButton(url: url, size: size)
            RevealButton(url: url)
        }.padding(.vertical, 3)
    }
}

struct ActionBar<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(spacing: 0) {
            Divider()
            HStack(spacing: 12) { content }.padding(.horizontal, 24).padding(.vertical, 12)
        }.background(.bar)
    }
}

struct FullDiskBanner: View {
    @ObservedObject var store = Store.shared
    var body: some View {
        if !store.fullDisk {
            Card(padding: 12) {
                HStack(spacing: 12) {
                    Image(systemName: "lock.open.trianglebadge.exclamationmark").font(.title2).foregroundStyle(Theme.warn)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Accès complet au disque non accordé").font(.headline)
                        Text("Sans lui, la corbeille, Safari, Mail et les sauvegardes iPhone restent invisibles. Ajoute Éclat dans la liste, puis relance l'appli.")
                            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    Button("Ouvrir le réglage") { openSettings(Pane.fullDisk) }
                    Button("Revérifier") { store.fullDisk = FS.hasFullDiskAccess }
                }
            }
        }
    }
}
