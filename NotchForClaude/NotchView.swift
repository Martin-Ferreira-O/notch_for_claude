import SwiftUI

// Step 1: placeholder vacío. La UI real (header + tareas + pill/expand) llega en steps 3-5.
struct NotchView: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(.ultraThinMaterial)
            .frame(width: 220, height: 40)
    }
}
