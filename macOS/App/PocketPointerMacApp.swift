import SwiftUI

@main
struct PocketPointerMacApp: App {
    @State private var model = MacAppModel()

    var body: some Scene {
        MenuBarExtra("PocketPointer", systemImage: menuBarIcon) {
            MenuBarContentView(model: model)
        }
        .menuBarExtraStyle(.window)

        Window("PocketPointer Mac Settings", id: "settings") {
            MacSettingsWindowView(model: model)
        }
        .windowResizability(.contentSize)

        Window("Pair New Device", id: "pairing") {
            PairingWindowView(model: model)
        }
        .windowResizability(.contentSize)
    }

    private var menuBarIcon: String {
        if !model.permissionManager.isGranted {
            return "exclamationmark.circle"
        }
        if model.connectedClientName != nil {
            return "cursorarrow.click.2"
        }
        return model.serverSnapshot.isRunning ? "cursorarrow.motionlines" : "cursorarrow"
    }
}
