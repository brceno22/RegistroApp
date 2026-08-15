import SwiftUI

@main
struct RegistroApp: App {
    @State private var model = RegistroModel()

    var body: some Scene {
        MenuBarExtra {
            MenuPanelView()
                .environment(model)
        } label: {
            Image(systemName: model.statusOK ? "tray.full.fill" : "tray")
        }
        .menuBarExtraStyle(.window)

        Window("Registro", id: "main") {
            MainWindowView()
                .environment(model)
        }
        .defaultSize(width: 920, height: 600)
        .defaultLaunchBehavior(.presented)

        Settings {
            SettingsView()
                .environment(model)
        }
        .commands {
            CommandGroup(replacing: .newItem) {}
        }
    }
}
