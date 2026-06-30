import Foundation
import SwiftUI

// MARK: - Parsing puro (aislado y testeable; el formato del transcript es interno/no documentado)

enum Transcript {
    struct Parsed {
        let model: String
        let contextUsed: Int
        let startTime: Date?
    }

    private static let isoFrac: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    private static let isoPlain = ISO8601DateFormatter()

    /// Los timestamps reales traen fracción de segundo, pero un timestamp a segundo
    /// entero también debe parsear (si no, runtime se quedaría en 0).
    static func date(from s: String) -> Date? {
        isoFrac.date(from: s) ?? isoPlain.date(from: s)
    }

    /// Última línea `assistant` → modelo + contexto usado; primer `timestamp` → inicio de sesión.
    /// `contextUsed = input + cache_creation + cache_read` (lo que ocupa la ventana de contexto).
    static func parse(_ text: String) -> Parsed? {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: true)

        var start: Date?
        for line in lines {
            guard let obj = object(line), let ts = obj["timestamp"] as? String,
                  let date = date(from: ts) else { continue }
            start = date
            break
        }

        for line in lines.reversed() {
            guard let obj = object(line),
                  obj["type"] as? String == "assistant",
                  let msg = obj["message"] as? [String: Any],
                  let model = msg["model"] as? String,
                  let usage = msg["usage"] as? [String: Any] else { continue }
            let used = int(usage["input_tokens"])
                + int(usage["cache_creation_input_tokens"])
                + int(usage["cache_read_input_tokens"])
            return Parsed(model: model, contextUsed: used, startTime: start)
        }
        return nil
    }

    private static func object(_ line: Substring) -> [String: Any]? {
        guard let data = line.data(using: .utf8) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    private static func int(_ v: Any?) -> Int { (v as? Int) ?? 0 }
}

enum Tasks {
    /// Un `N.json` → `TaskItem` (status mapeado por `TaskStatus.rawValue`).
    static func parse(_ data: Data) -> TaskItem? {
        guard let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let id = obj["id"] as? String,
              let subject = obj["subject"] as? String,
              let raw = obj["status"] as? String,
              let status = TaskStatus(rawValue: raw) else { return nil }
        let activeForm = obj["activeForm"] as? String ?? ""
        return TaskItem(id: id, subject: subject, activeForm: activeForm, status: status)
    }
}

/// Ventana de contexto por modelo. Default 200k; override por id conocido.
/// ponytail: todos los modelos actuales son 200k; el dict queda listo para cuando difieran.
func contextWindow(for model: String) -> Int {
    let known: [String: Int] = [:]
    return known[model] ?? 200_000
}

// MARK: - Watcher (poll de archivos)

/// Lee la sesión Claude Code activa (transcript + tasks) y puebla `ClaudeState`.
/// Sólo *lee* archivos; cero config del usuario.
@MainActor
final class ClaudeWatcher {
    let state: ClaudeState
    private let home: URL
    private var timer: Timer?

    private var startTime: Date?
    private var lastTranscript: (URL, Date)?
    private var lastTasks: (URL, Date)?

    init(state: ClaudeState) {
        self.state = state
        let env = ProcessInfo.processInfo.environment["NOTCH_CLAUDE_HOME"]
        home = env.map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude")
    }

    func start() {
        poll()
        // ponytail: poll 1s con chequeo de mtime, no FSEvents. Upgrade a DispatchSource si molesta el CPU.
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.poll()
        }
    }

    func poll() {
        pollHeader()
        pollTasks()
    }

    private func pollHeader() {
        let projects = home.appendingPathComponent("projects")
        guard let (url, mtime) = newestFile(under: projects, ext: "jsonl") else { return }
        let now = Date()

        if lastTranscript?.0 != url || lastTranscript?.1 != mtime {
            lastTranscript = (url, mtime)
            // ponytail: leo el archivo entero al cambiar; upgrade a leer-la-cola si el transcript crece mucho.
            if let text = try? String(contentsOf: url, encoding: .utf8),
               let parsed = Transcript.parse(text) {
                state.model = parsed.model
                state.contextUsed = parsed.contextUsed
                state.contextWindow = contextWindow(for: parsed.model)
                state.tokensLeft = max(0, state.contextWindow - parsed.contextUsed)
                startTime = parsed.startTime
            }
        }

        if let start = startTime { state.runtime = now.timeIntervalSince(start) }
        state.activity = now.timeIntervalSince(mtime) < 3 ? .running : .idle
    }

    private func pollTasks() {
        let root = home.appendingPathComponent("tasks")
        // El dir con el `*.json` más reciente = sesión activa (los `session-*` vacíos se ignoran solos).
        guard let (newest, mtime) = newestFile(under: root, ext: "json") else { return }
        let dir = newest.deletingLastPathComponent()

        guard lastTasks?.0 != dir || lastTasks?.1 != mtime else { return }
        lastTasks = (dir, mtime)

        let files = (try? FileManager.default.contentsOfDirectory(
            at: dir, includingPropertiesForKeys: nil)) ?? []
        let tasks = files
            .filter { $0.pathExtension == "json" }
            .compactMap { try? Data(contentsOf: $0) }
            .compactMap(Tasks.parse)
            .sorted { ($0.id as NSString).integerValue < ($1.id as NSString).integerValue }

        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
            state.tasks = tasks
        }
    }

    /// Archivo con la mtime más reciente bajo `root` (recursivo), con extensión `ext`.
    private func newestFile(under root: URL, ext: String) -> (URL, Date)? {
        let fm = FileManager.default
        guard let en = fm.enumerator(
            at: root,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else { return nil }

        var best: (URL, Date)?
        for case let url as URL in en where url.pathExtension == ext {
            let m = (try? url.resourceValues(forKeys: [.contentModificationDateKey])
                .contentModificationDate) ?? .distantPast
            if best == nil || m > best!.1 { best = (url, m) }
        }
        return best
    }
}
