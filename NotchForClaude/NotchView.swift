import SwiftUI

struct NotchView: View {
    var state: ClaudeState = .mock

    var body: some View {
        ExpandedView(state: state)
            .frame(width: 340)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(.ultraThinMaterial)
            )
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .padding(8)
    }
}

private struct ExpandedView: View {
    var state: ClaudeState

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            progressBar
            if !state.tasks.isEmpty {
                Divider().opacity(0.4)
                tasks
            }
        }
        .padding(14)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Circle()
                    .fill(state.activity == .running ? Color.green : Color.secondary)
                    .frame(width: 7, height: 7)
                Text("Claude Code").font(.headline)
                Spacer()
                Text(formatRuntime(state.runtime))
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            Text(state.model)
                .font(.caption)
                .foregroundStyle(.secondary)
            contextBar
        }
    }

    private var contextBar: some View {
        VStack(alignment: .leading, spacing: 3) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.quaternary)
                    Capsule()
                        .fill(.blue)
                        .frame(width: geo.size.width * state.contextFraction)
                }
            }
            .frame(height: 4)
            Text("~\(formatTokens(state.tokensLeft)) tok restantes")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    private var progressBar: some View {
        HStack(spacing: 8) {
            ProgressView(value: state.progress)
                .tint(.green)
            Text("\(state.completed)/\(state.total)")
                .font(.system(.caption2, design: .monospaced))
                .foregroundStyle(.secondary)
        }
    }

    private var tasks: some View {
        VStack(alignment: .leading, spacing: 7) {
            ForEach(state.tasks) { task in
                HStack(alignment: .top, spacing: 7) {
                    Image(systemName: task.status.icon)
                        .foregroundStyle(task.status.tint)
                        .font(.caption)
                        .frame(width: 14)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(task.subject).font(.caption).lineLimit(1)
                        if task.status == .inProgress {
                            Text(task.activeForm)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }
}

func formatTokens(_ n: Int) -> String {
    if n >= 1000 {
        return String(format: "%.0fk", Double(n) / 1000)
    }
    return "\(n)"
}
