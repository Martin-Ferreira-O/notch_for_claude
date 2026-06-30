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
        s.contextUsed = 43_453
        s.contextWindow = 200_000
        s.tokensLeft = 156_547
        s.activity = .running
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
