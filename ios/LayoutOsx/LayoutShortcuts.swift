import AppIntents

/// Frases para Siri y la app Atajos, sin configurar nada.
struct LayoutShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: ToggleLayoutIntent(),
            phrases: ["Alternar pantallas en \(.applicationName)", "Cambiar layout en \(.applicationName)"],
            shortTitle: "Alternar pantallas",
            systemImageName: "rectangle.2.swap"
        )
    }
}
