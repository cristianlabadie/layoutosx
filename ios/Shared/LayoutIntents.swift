import AppIntents
import WidgetKit

/// Alterna al siguiente perfil. Corre con el iPhone bloqueado (StandBy) sin pedir Face ID.
struct ToggleLayoutIntent: AppIntent {
    static let title: LocalizedStringResource = "Alternar pantallas"
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed
    static let openAppWhenRun = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let message = try await LayoutClient.toggle()
        WidgetCenter.shared.reloadAllTimelines()
        return .result(dialog: IntentDialog(stringLiteral: message))
    }
}

/// Aplica un perfil por nombre (botones del widget mediano, Siri y la app Atajos).
struct ApplyProfileIntent: AppIntent {
    static let title: LocalizedStringResource = "Aplicar perfil de pantallas"
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed
    static let openAppWhenRun = false

    @Parameter(title: "Perfil")
    var profile: String

    init() {}

    init(profile: String) {
        self.profile = profile
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let message = try await LayoutClient.apply(profile)
        WidgetCenter.shared.reloadAllTimelines()
        return .result(dialog: IntentDialog(stringLiteral: message))
    }
}
