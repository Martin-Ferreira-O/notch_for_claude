import SwiftUI

// Paleta del diseño 1A (Claude Code · Dynamic Island).
extension Color {
    static let claudeAccent = Color(red: 217 / 255, green: 119 / 255, blue: 87 / 255)   // #D97757
    static let claudeAccentLight = Color(red: 232 / 255, green: 145 / 255, blue: 107 / 255) // #E8916B
    static let claudeInk = Color(red: 28 / 255, green: 28 / 255, blue: 30 / 255)         // #1c1c1e
    static let claudeInkDeep = Color(red: 6 / 255, green: 6 / 255, blue: 6 / 255)        // #060606
}

struct NotchView: View {
    var state: ClaudeState = .mock
    /// Alto del notch físico: se reserva arriba para que el contenido caiga por debajo
    /// y el cuerpo negro se funda con el notch.
    var topInset: CGFloat = 0
    /// Ancho del notch físico: el pill colapsado se ajusta a él para encajar bajo la cámara.
    var notchWidth: CGFloat = 0
    /// El panel usa esto para auto-redimensionarse y re-centrarse bajo el notch.
    var onSizeChange: (CGSize) -> Void = { _ in }

    @State private var expanded = false
    @State private var collapseWork: DispatchWorkItem?
    @Namespace private var ns

    // Colapsado: negro puro = mismo negro del notch de la cámara. Expandido: el gradiente del diseño.
    private var fill: AnyShapeStyle {
        if expanded {
            return AnyShapeStyle(RadialGradient(
                colors: [.claudeInk, .claudeInkDeep],
                center: UnitPoint(x: 0.5, y: -0.08),
                startRadius: 0, endRadius: 320
            ))
        }
        return AnyShapeStyle(Color.black)
    }

    // Bordes superiores planos: la isla parece una prolongación del propio notch.
    private var shape: UnevenRoundedRectangle {
        let r: CGFloat = expanded ? 26 : 12   // colapsado: esquinas suaves, como el borde inferior del notch
        return UnevenRoundedRectangle(
            topLeadingRadius: 0, bottomLeadingRadius: r,
            bottomTrailingRadius: r, topTrailingRadius: 0,
            style: .continuous
        )
    }

    var body: some View {
        content
            .padding(.top, topInset)        // baja el contenido bajo el notch físico
            .background(shape.fill(fill))
            // Borde sutil sólo expandido; colapsado va a negro puro sin borde para
            // fundirse con el negro del notch de la cámara.
            .overlay(shape.strokeBorder(Color.white.opacity(expanded ? 0.07 : 0), lineWidth: 1))
            .clipShape(shape)
            .fixedSize()
            .padding(EdgeInsets(top: 0, leading: 8, bottom: 10, trailing: 8)) // aire para la sombra; top plano contra el notch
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
            PillView(state: state, ns: ns, notchWidth: notchWidth)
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
        withAnimation(.spring(response: 0.4, dampingFraction: 0.78)) {
            expanded = value
        }
    }
}

private struct SizeKey: PreferenceKey {
    static var defaultValue: CGSize = .zero
    static func reduce(value: inout CGSize, nextValue: () -> CGSize) { value = nextValue() }
}

// MARK: - Logo

/// El asterisco de Claude: 4 trazos cruzando el centro (24×24 del diseño 1A).
struct ClaudeMark: View {
    var size: CGFloat = 16
    var body: some View {
        Canvas { ctx, sz in
            let s = sz.width
            func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x / 24 * s, y: y / 24 * s) }
            var path = Path()
            path.move(to: p(12, 2.5));  path.addLine(to: p(12, 21.5))
            path.move(to: p(2.5, 12));  path.addLine(to: p(21.5, 12))
            path.move(to: p(5.2, 5.2)); path.addLine(to: p(18.8, 18.8))
            path.move(to: p(18.8, 5.2)); path.addLine(to: p(5.2, 18.8))
            ctx.stroke(path, with: .color(.claudeAccent),
                       style: StrokeStyle(lineWidth: 2.6 / 24 * s, lineCap: .round))
        }
        .frame(width: size, height: size)
    }
}

/// Punto vivo que late (cgpulse del diseño).
struct PulseDot: View {
    @State private var on = false
    var body: some View {
        Circle()
            .fill(Color.claudeAccent)
            .frame(width: 7, height: 7)
            .shadow(color: .claudeAccent, radius: 4)
            .opacity(on ? 0.3 : 1)
            .scaleEffect(on ? 0.75 : 1)
            .onAppear {
                withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { on = true }
            }
    }
}

// MARK: - Colapsado

private struct PillView: View {
    var state: ClaudeState
    var ns: Namespace.ID
    var notchWidth: CGFloat

    var body: some View {
        ClaudeMark(size: 17)
            .matchedGeometryEffect(id: "mark", in: ns)
            // ponytail: pulso de opacidad como única señal de actividad sin texto.
            .opacity(state.activity == .running ? pulse : 1)
            .frame(width: notchWidth > 0 ? notchWidth : 120, height: 22)
            .onAppear {
                guard state.activity == .running else { return }
                withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { pulse = 0.45 }
            }
    }

    @State private var pulse: Double = 1
}

// MARK: - Expandido

private struct ExpandedView: View {
    var state: ClaudeState
    var ns: Namespace.ID

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            contextSection
            if !state.tasks.isEmpty {
                tasksHeader
                Rectangle().fill(Color.white.opacity(0.07)).frame(height: 1)
                    .padding(.bottom, 4)
                tasks
            }
        }
        .padding(.top, 15)
        .padding(.bottom, 14)
    }

    private var header: some View {
        HStack(spacing: 9) {
            ClaudeMark(size: 17).matchedGeometryEffect(id: "mark", in: ns)
            Text("Claude Code")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color(white: 0.96))
                .matchedGeometryEffect(id: "title", in: ns)
            Text(state.model)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(Color.claudeAccentLight)
                .padding(.horizontal, 8).padding(.vertical, 2)
                .background(Capsule().fill(Color.claudeAccent.opacity(0.16)))
                .lineLimit(1)
            Spacer(minLength: 4)
            if state.activity == .running {
                PulseDot().matchedGeometryEffect(id: "dot", in: ns)
            }
            Text(formatRuntime(state.runtime))
                .font(.system(size: 12.5, weight: .semibold).monospacedDigit())
                .foregroundStyle(.white.opacity(0.65))
        }
        .padding(.horizontal, 17)
    }

    private var contextSection: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text("CONTEXTO")
                    .font(.system(size: 11, weight: .medium)).tracking(0.6)
                    .foregroundStyle(.white.opacity(0.5))
                Spacer()
                Text("\(formatTokens(state.tokensLeft)) tokens restantes")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.55))
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.1))
                    Capsule()
                        .fill(LinearGradient(colors: [.claudeAccent, .claudeAccentLight],
                                             startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(0, geo.size.width * state.contextFraction))
                }
            }
            .frame(height: 6)
            Text("\(Int((state.contextFraction * 100).rounded()))% usado")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.claudeAccentLight)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, 17)
        .padding(.top, 13)
    }

    private var tasksHeader: some View {
        HStack {
            Text("TAREAS")
                .font(.system(size: 11, weight: .medium)).tracking(0.6)
                .foregroundStyle(.white.opacity(0.5))
            Spacer()
            Text("\(state.completed) / \(state.total)")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.5))
        }
        .padding(.horizontal, 17)
        .padding(.vertical, 6)
    }

    private var tasks: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(state.tasks) { task in
                HStack(spacing: 10) {
                    TaskBullet(status: task.status)
                    Text(task.subject)
                        .font(.system(size: 12.5, weight: task.status == .inProgress ? .semibold : .medium))
                        .foregroundStyle(taskColor(task.status))
                        .strikethrough(task.status == .completed)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if task.status == .inProgress {
                        Text("RUNNING")
                            .font(.system(size: 9, weight: .bold)).tracking(0.7)
                            .foregroundStyle(Color.claudeAccentLight)
                    }
                }
                .padding(.vertical, 4)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.horizontal, 17)
    }

    private func taskColor(_ s: TaskStatus) -> Color {
        switch s {
        case .completed: return .white.opacity(0.4)
        case .inProgress: return .white
        case .pending: return .white.opacity(0.55)
        }
    }
}

/// Viñeta de estado: check relleno / anillo en curso / círculo vacío (diseño 1A).
private struct TaskBullet: View {
    var status: TaskStatus
    var body: some View {
        switch status {
        case .completed:
            Circle().fill(Color.claudeAccent).frame(width: 16, height: 16)
                .overlay(
                    Image(systemName: "checkmark")
                        .font(.system(size: 8, weight: .heavy))
                        .foregroundStyle(Color(red: 42 / 255, green: 20 / 255, blue: 8 / 255))
                )
        case .inProgress:
            // ponytail: anillo estático con punto; el latido del header ya comunica actividad.
            ZStack {
                Circle().stroke(Color.claudeAccent, lineWidth: 2)
                Circle().fill(Color.claudeAccent).frame(width: 5, height: 5)
            }
            .frame(width: 16, height: 16)
        case .pending:
            Circle().stroke(Color.white.opacity(0.22), lineWidth: 1.5).frame(width: 16, height: 16)
        }
    }
}

func formatTokens(_ n: Int) -> String {
    if n >= 1000 { return String(format: "%.1fk", Double(n) / 1000) }
    return "\(n)"
}
