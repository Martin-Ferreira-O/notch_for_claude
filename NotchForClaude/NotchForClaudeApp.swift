import SwiftUI
import AppKit

@main
struct NotchForClaudeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        // App accesoria sin ventana normal; el UI vive en un NSPanel (ver AppDelegate).
        Settings { EmptyView() }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let state = ClaudeState()
    private var panel: NotchPanel?
    private var watcher: ClaudeWatcher?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // ponytail: no levantar el panel bajo XCTest (el host se lanza para correr los units).
        if NSClassFromString("XCTestCase") != nil { return }
        watcher = ClaudeWatcher(state: state)
        watcher?.start()
        panel = NotchPanel(state: state)
        panel?.show()
    }
}
