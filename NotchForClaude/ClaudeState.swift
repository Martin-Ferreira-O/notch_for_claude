import SwiftUI

enum Activity {
    case running, idle
}

enum TaskStatus: String {
    case pending
    case inProgress = "in_progress"
    case completed

    /// Mapeo a etiqueta visible (es): in_progress→Running · pending→Waiting · completed→Finished.
    var label: String {
        switch self {
        case .pending: return "En espera"
        case .inProgress: return "En curso"
        case .completed: return "Listo"
        }
    }

    var icon: String {
        switch self {
        case .pending: return "circle"
        case .inProgress: return "circle.dotted"
        case .completed: return "checkmark.circle.fill"
        }
    }

    var tint: Color {
        switch self {
        case .pending: return .secondary
        case .inProgress: return .blue
        case .completed: return .green
        }
    }
}

struct TaskItem: Identifiable {
    let id: String
    let subject: String
    let activeForm: String
    let status: TaskStatus
}

/// Estado observable que refleja la sesión Claude Code activa. Lo puebla `ClaudeWatcher` (step 5).
@Observable
final class ClaudeState {
    var model: String = "—"
    var runtime: TimeInterval = 0
    var contextUsed: Int = 0
    var contextWindow: Int = 200_000
    var tokensLeft: Int = 0
    var activity: Activity = .idle
    var tasks: [TaskItem] = []

    // Campos de la barra siempre-visible (los puebla ClaudeWatcher leyendo archivos).
    var branch: String = ""
    var project: String = "—"
    var lastMessage: String = ""
    var openSessions: Int = 0
    var tokensToday: Int = 0
    var lastActivity: Date? = nil

    var completed: Int { tasks.filter { $0.status == .completed }.count }
    var total: Int { tasks.count }
    var progress: Double { total == 0 ? 0 : Double(completed) / Double(total) }
    var contextFraction: Double {
        contextWindow == 0 ? 0 : min(1, Double(contextUsed) / Double(contextWindow))
    }

    /// Tarea actual = la primera en curso (para el pill colapsado).
    var currentTask: TaskItem? {
        tasks.first { $0.status == .inProgress } ?? tasks.first { $0.status == .pending }
    }

    static var mock: ClaudeState {
        let s = ClaudeState()
        s.model = "claude-opus-4-8"
        s.runtime = 372
        s.contextUsed = 54_000
        s.contextWindow = 200_000
        s.tokensLeft = 146_000
        s.activity = .idle
        s.branch = "main"
        s.project = "notch_for_claude"
        s.lastMessage = "Done. The fix is live and the notch is restarted (pid 58446). What I changed (TranscriptReader)…"
        s.openSessions = 1
        s.tokensToday = 456_000
        s.lastActivity = Date().addingTimeInterval(-43 * 60)
        s.tasks = [
            TaskItem(id: "1", subject: "Provisioning scripts", activeForm: "Escribiendo provisioning", status: .completed),
            TaskItem(id: "2", subject: "Configurar base de datos", activeForm: "Configurando Postgres", status: .inProgress),
            TaskItem(id: "3", subject: "Deploy a VPS", activeForm: "Preparando deploy", status: .pending),
        ]
        return s
    }
}

/// Formatea un intervalo a m:ss o h:mm.
func formatRuntime(_ t: TimeInterval) -> String {
    let total = Int(t)
    let h = total / 3600
    let m = (total % 3600) / 60
    let s = total % 60
    return h > 0 ? String(format: "%d:%02d", h, m) : String(format: "%d:%02d", m, s)
}

/// "claude-opus-4-8" → "Opus 4.8". Quita el prefijo, capitaliza la familia y une la versión con punto.
/// ponytail: corta en las 2 primeras partes numéricas (ignora sufijos de fecha tipo -20251001).
func modelDisplay(_ id: String) -> String {
    var s = id
    if s.hasPrefix("claude-") { s.removeFirst("claude-".count) }
    let parts = s.split(separator: "-")
    guard let family = parts.first else { return id }
    let nums = parts.dropFirst().prefix { $0.allSatisfy(\.isNumber) }.prefix(2)
    let name = family.prefix(1).uppercased() + String(family.dropFirst())
    return nums.isEmpty ? name : name + " " + nums.joined(separator: ".")
}

/// Antigüedad compacta estilo foto: "43m ago" / "3h ago" / "2d ago" / "now".
func formatAgo(_ date: Date, now: Date = Date()) -> String {
    let s = Int(max(0, now.timeIntervalSince(date)))
    switch s {
    case ..<60: return "now"
    case ..<3600: return "\(s / 60)m ago"
    case ..<86400: return "\(s / 3600)h ago"
    default: return "\(s / 86400)d ago"
    }
}
