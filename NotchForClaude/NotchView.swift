import SwiftUI

struct NotchView: View {
    var state: ClaudeState = .mock
    /// El panel usa esto para auto-redimensionarse y re-centrarse bajo el notch.
    var onSizeChange: (CGSize) -> Void = { _ in }

    @State private var expanded = false
    @State private var collapseWork: DispatchWorkItem?
    @Namespace private var ns

    var body: some View {
        content
            .background(
                RoundedRectangle(cornerRadius: expanded ? 18 : 14, style: .continuous)
                    .fill(.ultraThinMaterial)
            )
            .clipShape(RoundedRectangle(cornerRadius: expanded ? 18 : 14, style: .continuous))
            .fixedSize()
            .padding(10)               // aire para la sombra del panel
            .background(sizeReader)
            .onPreferenceChange(SizeKey.self) { onSizeChange($0) }
            .onHover(perform: hover)
            .onTapGesture { setExpanded(!expanded) }
    }

    @ViewBuilder
    private var content: some View {
        if expanded {
            ExpandedView(state: state, ns: ns).frame(width: 340)
        } else {
            PillView(state: state, ns: ns)
        }
    }

    private var sizeReader: some View {
        GeometryReader { proxy in
            Color.clear.preference(key: SizeKey.self, value: proxy.size)
        }
    }

    private func hover(_ inside: Bool) {
        collapseWork?.cancel()
        if inside {
            setExpanded(true)
        } else {
            // ponytail: colapso con delay vía asyncAfter, no un framework de gestos.
            let work = DispatchWorkItem { setExpanded(false) }
            collapseWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45, execute: work)
        }
    }

    private func setExpanded(_ value: Bool) {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) {
            expanded = value
        }
    }
}

private struct SizeKey: PreferenceKey {
    static var defaultValue: CGSize = .zero
    static func reduce(value: inout CGSize, nextValue: () -> CGSize) { value = nextValue() }
}

private struct PillView: View {
    var state: ClaudeState
    var ns: Namespace.ID

    var body: some View {
        HStack(spacing: 7) {
            StatusDot(running: state.activity == .running)
                .matchedGeometryEffect(id: "dot", in: ns)
            Text("Claude Code")
                .font(.subheadline.weight(.semibold))
                .matchedGeometryEffect(id: "title", in: ns)
            if let task = state.currentTask {
                Text(task.subject)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
    }
}

private struct StatusDot: View {
    var running: Bool
    var body: some View {
        Circle()
            .fill(running ? Color.green : Color.secondary)
            .frame(width: 8, height: 8)
    }
}

private struct ExpandedView: View {
    var state: ClaudeState
    var ns: Namespace.ID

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
            HStack(spacing: 7) {
                StatusDot(running: state.activity == .running)
                    .matchedGeometryEffect(id: "dot", in: ns)
                Text("Claude Code")
                    .font(.headline)
                    .matchedGeometryEffect(id: "title", in: ns)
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
                    Capsule().fill(.blue)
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
            ProgressView(value: state.progress).tint(.green)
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
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }
}

func formatTokens(_ n: Int) -> String {
    if n >= 1000 { return String(format: "%.0fk", Double(n) / 1000) }
    return "\(n)"
}
