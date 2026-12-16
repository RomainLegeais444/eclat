import Foundation
import FoundationModels

struct ChatMsg: Identifiable {
    let id = UUID()
    let fromUser: Bool
    var text: String
}

/// Assistant IA local : le modèle d'Apple tourne sur le Mac, rien ne sort de la machine.
@MainActor
final class AIService: ObservableObject {
    @Published var messages: [ChatMsg] = []
    @Published var busy = false

    static let instructions = """
    Tu es l'assistant d'Éclat, une application de nettoyage et de sécurité pour macOS. \
    Tu réponds en français, en tutoyant, de façon courte et concrète. \
    Tu t'appuies sur les données de ce Mac qui te sont fournies ; si une donnée manque, dis-le. \
    Tu ne supprimes rien toi-même : tu recommandes, l'utilisateur décide. \
    Ne recommande jamais de supprimer des documents personnels, des photos ni des fichiers système. \
    En cas de doute, conseille de garder le fichier.
    """

    var available: Bool {
        if case .available = SystemLanguageModel.default.availability { return true }
        return false
    }

    var unavailableReason: String {
        switch SystemLanguageModel.default.availability {
        case .available: return ""
        case .unavailable(let r): return "Le modèle local d'Apple n'est pas prêt (\(String(describing: r))). Active Apple Intelligence dans Réglages Système."
        @unknown default: return "Modèle local indisponible."
        }
    }

    /// Réponse unique, diffusée au fur et à mesure.
    func ask(_ prompt: String, onPartial: @escaping (String) -> Void) async -> String {
        guard available else { let m = unavailableReason; onPartial(m); return m }
        let session = LanguageModelSession(instructions: Self.instructions)
        var last = ""
        do {
            for try await part in session.streamResponse(to: String(prompt.prefix(9000))) {
                last = part.content
                onPartial(last)
            }
        } catch {
            last = last.isEmpty ? "L'IA n'a pas pu répondre : \(error.localizedDescription)" : last
            onPartial(last)
        }
        return last
    }

    func explain(url: URL, size: Int64) async -> AsyncStream<String> {
        let kind = FS.isDir(url) ? "dossier" : "fichier"
        let prompt = """
        Voici un \(kind) trouvé sur ce Mac.
        Chemin : \(FS.pretty(url))
        Taille : \(FS.fmt(size))
        Dernière modification : \(FS.ago(FS.modDate(url)))
        Réponds en 3 lignes courtes : 1. ce que c'est et quelle application l'a créé, \
        2. si on peut le supprimer (Oui, Avec prudence ou Non), 3. la conséquence si on le supprime.
        """
        return AsyncStream { cont in
            Task { _ = await self.ask(prompt) { cont.yield($0) }; cont.finish() }
        }
    }

    func send(_ text: String, context: String) async {
        let history = messages.suffix(4).map { ($0.fromUser ? "Utilisateur : " : "Assistant : ") + String($0.text.prefix(500)) }.joined(separator: "\n")
        messages.append(ChatMsg(fromUser: true, text: text))
        messages.append(ChatMsg(fromUser: false, text: ""))
        let idx = messages.count - 1
        busy = true
        let prompt = "État actuel de ce Mac :\n\(context)\n\n" + (history.isEmpty ? "" : "Échanges précédents :\n\(history)\n\n") + "Question : \(text)"
        _ = await ask(prompt) { [weak self] partial in
            guard let self, idx < self.messages.count else { return }
            self.messages[idx].text = partial
        }
        busy = false
    }
}
