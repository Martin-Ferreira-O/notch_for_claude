import Foundation
import SwiftUI
import Darwin   // kill(pid, 0) para detectar sesiones CLI vivas

// MARK: - Parsing puro (aislado y testeable; el formato del transcript es interno/no documentado)

enum Transcript {
    struct Parsed {
        let model: String
        let contextUsed: Int
        let startTime: Date?
        let gitBranch: String?
        let cwd: String?
        let lastText: String?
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
            return Parsed(model: model, contextUsed: used, startTime: start,
                          gitBranch: obj["gitBranch"] as? String,
                          cwd: obj["cwd"] as? String,
                          lastText: messageText(from: msg["content"]))
        }
        return nil
    }

    /// Texto plano del último mensaje del asistente (concatena los bloques `type=="text"`).
    private static func messageText(from content: Any?) -> String? {
        guard let blocks = content as? [[String: Any]] else { return nil }
        let parts = blocks.compactMap { ($0["type"] as? String) == "text" ? $0["text"] as? String : nil }
        let joined = parts.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        return joined.isEmpty ? nil : joined
    }

    private static func object(_ line: Substring) -> [String: Any]? {
        guard let data = line.data(using: .utf8) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    private static func int(_ v: Any?) -> Int { (v as? Int) ?? 0 }

    /// Suma input+output de las líneas `assistant` cuyo timestamp empieza con `dayPrefix` (ej "2026-06-30").
    /// ponytail: input+output sin cache, para acercarse al "today" que muestra Claude Code; calibrar el knob.
    static func tokensOnDay(_ text: String, dayPrefix: String) -> Int {
        var sum = 0
        for line in text.split(separator: "\n", omittingEmptySubsequences: true) {
            guard let obj = object(line),
                  obj["type"] as? String == "assistant",
                  let ts = obj["timestamp"] as? String, ts.hasPrefix(dayPrefix),
                  let msg = obj["message"] as? [String: Any],
                  let usage = msg["usage"] as? [String: Any] else { continue }
            sum += int(usage["input_tokens"]) + int(usage["output_tokens"])
        }
        return sum
    }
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

/// Nombres candidatos del dir de tareas de una sesión, en orden de preferencia.
/// Claude Code actual usa `session-<primeros-8-del-uuid>`; las sesiones viejas usaban el uuid completo.
func sessionTasksDirNames(for sessionId: String) -> [String] {
    ["session-" + sessionId.prefix(8), sessionId]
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
    private var currentSessionId: String?
    private var lastTranscript: (URL, Date)?
    private var lastTasks: (URL, Date)?
    private var pollCount = 0

    /// Día actual en UTC (los timestamps del transcript son UTC/Z) para sumar "tokens hoy".
    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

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
        pollCount += 1
        let sessionId = pollHeader()
        state.openSessions = countOpenSessions()
        // ponytail: tokens-hoy cada ~30 ticks (30s), no cada segundo; escanea sólo transcripts recientes.
        if pollCount % 30 == 1 { state.tokensToday = computeTokensToday(now: Date()) }
        if let sessionId { pollTasks(sessionId: sessionId) }
    }

    /// Resuelve la sesión activa (transcript más nuevo entre proyectos, sin subagentes),
    /// puebla header y devuelve su sessionId. Devuelve nil si no hay sesión o está inactiva.
    private func pollHeader() -> String? {
        let projects = home.appendingPathComponent("projects")
        // Excluye `…/subagents/agent-*.jsonl`: si no, la tarjeta parpadea al transcript del subagente.
        guard let (url, mtime) = newestFile(under: projects, ext: "jsonl",
                                            accept: { !$0.path.contains("/subagents/") }) else {
            clearSession()
            currentSessionId = nil
            return nil
        }
        let now = Date()

        // ponytail: barra SIEMPRE visible → NO se vacía por inactividad; la última sesión queda
        // mostrada en IDLE (con su "hace X"). Sólo se limpia si no hay ningún transcript (guard de arriba).
        let sessionId = url.deletingPathExtension().lastPathComponent
        if sessionId != currentSessionId {
            // Cambió la sesión: limpiar números/tareas viejos antes de que llegue su primera
            // línea `assistant` (que recién mostrará el contexto real, p.ej. 0% al iniciar).
            currentSessionId = sessionId
            clearSession()
            lastTranscript = nil
            lastTasks = nil
        }

        if lastTranscript?.0 != url || lastTranscript?.1 != mtime {
            lastTranscript = (url, mtime)
            // ponytail: leo el archivo entero al cambiar; upgrade a leer-la-cola si el transcript crece mucho.
            if let text = try? String(contentsOf: url, encoding: .utf8),
               let parsed = Transcript.parse(text) {
                state.model = parsed.model
                state.contextUsed = parsed.contextUsed
                state.contextWindow = contextWindow(for: parsed.model)
                state.tokensLeft = max(0, state.contextWindow - parsed.contextUsed)
                state.branch = parsed.gitBranch ?? ""
                state.project = parsed.cwd.map { URL(fileURLWithPath: $0).lastPathComponent } ?? "—"
                state.lastMessage = parsed.lastText ?? ""
                startTime = parsed.startTime
            }
        }

        if let start = startTime { state.runtime = now.timeIntervalSince(start) }
        state.lastActivity = mtime
        state.activity = now.timeIntervalSince(mtime) < 3 ? .running : .idle
        return sessionId
    }

    private func pollTasks(sessionId: String) {
        let root = home.appendingPathComponent("tasks")
        // Sólo el dir de ESTA sesión; si no existe/está vacío, esta sesión no tiene to-do list.
        guard let dir = sessionTasksDir(root, sessionId),
              let (_, mtime) = newestFile(under: dir, ext: "json") else {
            if !state.tasks.isEmpty {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { state.tasks = [] }
            }
            lastTasks = nil
            return
        }

        // Guard sobre el json más nuevo del dir: capta reescrituras de status in-place
        // (cambian el mtime del archivo, no el del directorio).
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

    /// Vacía el estado al estado "sin datos" (sesión nueva sin respuestas aún, o sin sesión activa).
    private func clearSession() {
        state.model = "—"
        state.contextUsed = 0
        state.contextWindow = 200_000
        state.tokensLeft = 200_000
        state.runtime = 0
        state.branch = ""
        state.project = "—"
        state.lastMessage = ""
        state.lastActivity = nil
        startTime = nil
        if !state.tasks.isEmpty {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { state.tasks = [] }
        }
    }

    /// Nº de sesiones CLI vivas = archivos `~/.claude/sessions/<pid>.json` con su proceso aún vivo.
    private func countOpenSessions() -> Int {
        let dir = home.appendingPathComponent("sessions")
        let files = (try? FileManager.default.contentsOfDirectory(
            at: dir, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" && pidAlive($0) }.count
    }

    /// El archivo se llama `<pid>.json`; `kill(pid, 0) == 0` ⇒ el proceso sigue vivo (descarta stale).
    private func pidAlive(_ sessionFile: URL) -> Bool {
        guard let pid = Int32(sessionFile.deletingPathExtension().lastPathComponent) else { return true }
        return kill(pid, 0) == 0
    }

    /// Suma "tokens hoy" sobre los transcripts modificados recientemente (poda los históricos).
    private func computeTokensToday(now: Date) -> Int {
        let projects = home.appendingPathComponent("projects")
        let today = Self.dayFormatter.string(from: now)
        let fm = FileManager.default
        guard let en = fm.enumerator(at: projects,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]) else { return 0 }
        var sum = 0
        for case let url as URL in en where url.pathExtension == "jsonl" {
            let m = (try? url.resourceValues(forKeys: [.contentModificationDateKey])
                .contentModificationDate) ?? .distantPast
            // ponytail: poda por mtime (~36h cubre el desfase UTC/local); el filtro real es por timestamp.
            guard now.timeIntervalSince(m) < 36 * 3600 else { continue }
            if let text = try? String(contentsOf: url, encoding: .utf8) {
                sum += Transcript.tokensOnDay(text, dayPrefix: today)
            }
        }
        return sum
    }

    /// Dir de tareas existente para `sessionId` (formato nuevo `session-xxxx`, fallback uuid completo).
    private func sessionTasksDir(_ root: URL, _ sessionId: String) -> URL? {
        let fm = FileManager.default
        return sessionTasksDirNames(for: sessionId)
            .map { root.appendingPathComponent($0) }
            .first { fm.fileExists(atPath: $0.path) }
    }

    /// Archivo con la mtime más reciente bajo `root` (recursivo), con extensión `ext` y que pase `accept`.
    private func newestFile(under root: URL, ext: String,
                            accept: (URL) -> Bool = { _ in true }) -> (URL, Date)? {
        let fm = FileManager.default
        guard let en = fm.enumerator(
            at: root,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else { return nil }

        var best: (URL, Date)?
        for case let url as URL in en where url.pathExtension == ext && accept(url) {
            let m = (try? url.resourceValues(forKeys: [.contentModificationDateKey])
                .contentModificationDate) ?? .distantPast
            if best == nil || m > best!.1 { best = (url, m) }
        }
        return best
    }
}
