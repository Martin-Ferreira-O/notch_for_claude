import SwiftUI

// Paleta del diseño (Claude Code · barra del notch).
extension Color {
    static let claudeAccent = Color(red: 217 / 255, green: 119 / 255, blue: 87 / 255)   // #D97757
    static let claudeAccentLight = Color(red: 232 / 255, green: 145 / 255, blue: 107 / 255) // #E8916B
    static let claudeInk = Color(red: 28 / 255, green: 28 / 255, blue: 30 / 255)         // #1c1c1e
    static let claudeInkDeep = Color(red: 6 / 255, green: 6 / 255, blue: 6 / 255)        // #060606
}

/// Barra de estado SIEMPRE visible bajo el notch. Fila superior con los stats globales a los
/// LADOS de la cámara (alas), y una tarjeta a lo ancho con la sesión activa. No se expande/colapsa.
struct NotchView: View {
    var state: ClaudeState = .mock
    /// Alto del notch físico: la fila superior ocupa esta banda, a los lados de la cámara.
    var topInset: CGFloat = 0
    /// Ancho del notch físico: hueco central que se deja libre para la cámara.
    var notchWidth: CGFloat = 0
    /// El panel usa esto para auto-redimensionarse y re-centrarse bajo el notch.
    var onSizeChange: (CGSize) -> Void = { _ in }

    /// Ancho fijo de la tarjeta. El panel se centra en el notch, así el hueco central cae en la cámara.
    private let cardWidth: CGFloat = 540

    /// Colapsado (sin hover): sólo la banda superior (agentes + tokens), a la altura de la menu bar.
    /// Con hover: se despliega hacia abajo la tarjeta de sesión (mensaje + badges).
    @State private var expanded = false
    @State private var collapseWork: DispatchWorkItem?

    var body: some View {
        card
            .background(sizeReader)
            .onPreferenceChange(SizeKey.self) { onSizeChange($0) }
    }

    private var card: some View {
        content
            .frame(width: cardWidth)
            .background(shape.fill(fill))
            .overlay(shape.strokeBorder(Color.white.opacity(0.07), lineWidth: 1))
            .clipShape(shape)
            .contentShape(shape)
            .onHover(perform: hover)
            .padding(EdgeInsets(top: 0, leading: 8, bottom: 10, trailing: 8)) // aire para la sombra
    }

    private func hover(_ inside: Bool) {
        collapseWork?.cancel()
        if inside {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.82)) { expanded = true }
        } else {
            // ponytail: colapso con pequeño delay para no parpadear al rozar el borde.
            let work = DispatchWorkItem {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.82)) { expanded = false }
            }
            collapseWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: work)
        }
    }

    // Bordes superiores planos: la tarjeta se funde con el notch.
    private var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: 0, bottomLeadingRadius: 22,
                               bottomTrailingRadius: 22, topTrailingRadius: 0, style: .continuous)
    }
    private var fill: AnyShapeStyle {
        AnyShapeStyle(LinearGradient(colors: [Color(white: 0.11), Color(white: 0.045)],
                                     startPoint: .top, endPoint: .bottom))
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            topBand
            if expanded {
                VStack(alignment: .leading, spacing: 0) {
                    Rectangle().fill(Color.white.opacity(0.06)).frame(height: 1)
                        .padding(.horizontal, 12).padding(.top, 2)
                    sessionCard.padding(.top, 8)
                }
                .transition(.opacity)
            }
        }
        .padding(.bottom, expanded ? 12 : 0)
    }

    // MARK: Banda superior (alas a los lados de la cámara)

    private var topBand: some View {
        HStack(spacing: 0) {
            HStack(spacing: 7) {
                ClaudeMark(size: 15)
                Text("\(state.openSessions) agent\(state.openSessions == 1 ? "" : "s")")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Color(white: 0.96))
                    .lineLimit(1).minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Color.clear.frame(width: notchWidth)   // hueco para la cámara

            HStack(spacing: 6) {
                Image(systemName: "bolt.fill").font(.system(size: 9))
                    .foregroundStyle(Color.claudeAccentLight)
                Text("\(formatTokens(state.tokensToday)) today")
                Text("·").foregroundStyle(.white.opacity(0.3))
                Text("\(state.openSessions) open")
            }
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.white.opacity(0.6))
            .lineLimit(1).minimumScaleFactor(0.85)
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .frame(height: max(topInset, 24))
        .padding(.horizontal, 18)
    }

    // MARK: Tarjeta de sesión

    private var sessionCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                // Puntito de estado: relleno cuando corre, anillo tenue en IDLE.
                Circle()
                    .fill(state.activity == .running ? Color.claudeAccent : Color.white.opacity(0.25))
                    .frame(width: 9, height: 9)
                ClaudeMark(size: 16)
                Text(state.project)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                if !state.branch.isEmpty {
                    HStack(spacing: 3) {
                        Image(systemName: "arrow.triangle.branch").font(.system(size: 10, weight: .semibold))
                        Text(state.branch).font(.system(size: 12, weight: .medium))
                    }
                    .foregroundStyle(.white.opacity(0.45))
                    .lineLimit(1)
                }
                Spacer(minLength: 6)
                if let ts = state.lastActivity {
                    Text(formatAgo(ts))
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.4))
                }
            }

            if !state.lastMessage.isEmpty {
                Text(state.lastMessage)
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.82))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 8) {
                badge {
                    Image(systemName: state.activity == .running ? "circle.fill" : "moon.fill")
                        .font(.system(size: 8))
                        .foregroundStyle(state.activity == .running ? Color.claudeAccent : .white.opacity(0.6))
                    Text(state.activity == .running ? "RUNNING" : "IDLE")
                }
                .help(state.activity == .running ? "Claude está procesando algo ahora mismo" : "Claude está inactivo, sin tareas en curso")
                badge {
                    Image(systemName: "camera.aperture").font(.system(size: 10)).foregroundStyle(.white.opacity(0.5))
                    Text(modelDisplay(state.model))
                }
                .help("Modelo de IA usado en la sesión activa")
                badge {
                    Image(systemName: "circle.slash").font(.system(size: 10)).foregroundStyle(.white.opacity(0.5))
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.14)).frame(width: 46, height: 5)
                        Capsule().fill(Color.white.opacity(0.7))
                            .frame(width: max(0, 46 * state.contextFraction), height: 5)
                    }
                    Text("\(Int((state.contextFraction * 100).rounded()))%")
                }
                .help("Porcentaje de la ventana de contexto ya utilizado en esta sesión")
                Spacer(minLength: 0)
            }

            if !state.tasks.isEmpty { tasksCompact }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.045)))
        .padding(.horizontal, 10)
    }

    private var tasksCompact: some View {
        VStack(alignment: .leading, spacing: 5) {
            // ponytail: tope de 4 tareas para acotar el alto; subir si hace falta.
            ForEach(state.tasks.prefix(4)) { task in
                HStack(spacing: 9) {
                    TaskBullet(status: task.status)
                    Text(task.subject)
                        .font(.system(size: 12, weight: task.status == .inProgress ? .semibold : .regular))
                        .foregroundStyle(taskColor(task.status))
                        .strikethrough(task.status == .completed)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(.top, 2)
        .transition(.opacity)
    }

    /// Pastilla de badge: íconos + texto en un HStack con fondo cápsula sutil.
    private func badge<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        HStack(spacing: 5) { content() }
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.white.opacity(0.85))
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(Capsule().fill(Color.white.opacity(0.05)))
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.09), lineWidth: 1))
    }

    private func taskColor(_ s: TaskStatus) -> Color {
        switch s {
        case .completed: return .white.opacity(0.4)
        case .inProgress: return .white
        case .pending: return .white.opacity(0.55)
        }
    }

    private var sizeReader: some View {
        GeometryReader { proxy in
            Color.clear.preference(key: SizeKey.self, value: proxy.size)
        }
    }
}

private struct SizeKey: PreferenceKey {
    static var defaultValue: CGSize = .zero
    static func reduce(value: inout CGSize, nextValue: () -> CGSize) { value = nextValue() }
}

// MARK: - Logo

/// El asterisco de Claude: 4 trazos cruzando el centro (24×24 del diseño).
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

// MARK: - Tareas

/// Viñeta de estado: check relleno / anillo en curso / círculo vacío.
private struct TaskBullet: View {
    var status: TaskStatus
    var body: some View {
        switch status {
        case .completed:
            Circle().fill(Color.claudeAccent).frame(width: 15, height: 15)
                .overlay(
                    Image(systemName: "checkmark")
                        .font(.system(size: 7.5, weight: .heavy))
                        .foregroundStyle(Color(red: 42 / 255, green: 20 / 255, blue: 8 / 255))
                )
        case .inProgress:
            ZStack {
                Circle().stroke(Color.claudeAccent, lineWidth: 2)
                Circle().fill(Color.claudeAccent).frame(width: 5, height: 5)
            }
            .frame(width: 15, height: 15)
        case .pending:
            Circle().stroke(Color.white.opacity(0.22), lineWidth: 1.5).frame(width: 15, height: 15)
        }
    }
}

func formatTokens(_ n: Int) -> String {
    if n >= 1_000_000 { return String(format: "%.1fM", Double(n) / 1_000_000) }
    if n >= 1_000 { return "\(Int((Double(n) / 1000).rounded()))k" }
    return "\(n)"
}
