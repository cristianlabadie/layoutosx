import SwiftUI
import WidgetKit

@main
struct LayoutOsxApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

@MainActor
final class LayoutModel: ObservableObject {
    @Published var data: ProfilesResponse?
    @Published var error: String?
    @Published var busy: String?   // perfil (o "toggle") que se está aplicando
    @Published var changes = 0     // sube con cada cambio exitoso (dispara la vibración)

    func refresh() async {
        do {
            data = try await LayoutClient.profiles()
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }

    func run(_ key: String, _ action: @escaping () async throws -> String) async {
        busy = key
        defer { busy = nil }
        do {
            _ = try await action()
            error = nil
            changes += 1
            WidgetCenter.shared.reloadAllTimelines()
        } catch {
            self.error = error.localizedDescription
        }
        await refresh()
    }
}

struct ContentView: View {
    @StateObject private var model = LayoutModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack {
            List {
                if let error = model.error {
                    Section {
                        Label(error, systemImage: "wifi.exclamationmark")
                            .foregroundStyle(.orange)
                    }
                }

                Section {
                    Button {
                        Task { await model.run("toggle") { try await LayoutClient.toggle() } }
                    } label: {
                        HStack {
                            Label("Alternar", systemImage: "rectangle.2.swap")
                                .font(.headline)
                            Spacer()
                            if model.busy == "toggle" { ProgressView() }
                        }
                    }
                    .disabled(model.busy != nil)
                }

                Section("Perfiles") {
                    if let data = model.data, !data.profiles.isEmpty {
                        ForEach(data.profiles) { profile in
                            ProfileRow(
                                profile: profile,
                                active: profile.name == data.current,
                                busy: model.busy == profile.name
                            ) {
                                Task { await model.run(profile.name) { try await LayoutClient.apply(profile.name) } }
                            }
                            .disabled(model.busy != nil)
                        }
                    } else if model.data != nil {
                        Text("Guarda perfiles desde el panel del Mac.")
                            .foregroundStyle(.secondary)
                    } else {
                        HStack { ProgressView(); Text("Conectando con el Mac…").foregroundStyle(.secondary) }
                    }
                }

                Section("Widget") {
                    Label("Mantén presionada la pantalla de inicio o StandBy, toca + y busca LayoutOsx.", systemImage: "square.grid.2x2")
                    Label("En el Centro de Control también puedes agregar el botón “Alternar pantallas”.", systemImage: "switch.2")
                    Label("Mac: \(Config.baseURL)", systemImage: "desktopcomputer")
                        .foregroundStyle(.secondary)
                }
                .font(.footnote)
            }
            .navigationTitle("Pantallas")
            .sensoryFeedback(.success, trigger: model.changes)
            .refreshable { await model.refresh() }
            .task { await model.refresh() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { Task { await model.refresh() } }
            }
        }
    }
}

private struct ProfileRow: View {
    let profile: Profile
    let active: Bool
    let busy: Bool
    let apply: () -> Void

    var body: some View {
        Button(action: apply) {
            HStack(spacing: 14) {
                ScreensView(screens: profile.screens, lineWidth: 1.4)
                    .frame(width: 64, height: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(profile.name).font(.headline)
                    Text(summary).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if busy {
                    ProgressView()
                } else if active {
                    Label("En uso", systemImage: "checkmark.circle.fill")
                        .labelStyle(.iconOnly)
                        .foregroundStyle(.green)
                        .font(.title3)
                }
            }
            .padding(.vertical, 4)
        }
        .tint(.primary)
        .accessibilityLabel("\(profile.name)\(active ? ", en uso" : "")")
    }

    private var summary: String {
        guard let main = profile.screens.first(where: \.isMain),
              let other = profile.screens.first(where: { !$0.isMain }) else {
            return profile.screens.count == 1 ? "1 pantalla" : "\(profile.screens.count) pantallas"
        }
        let below = other.y >= main.y + main.height
        let above = other.y + other.height <= main.y
        let place = below ? "debajo" : above ? "arriba" : (other.x < main.x ? "a la izquierda" : "a la derecha")
        return "\(other.shortName) \(place)"
    }
}

#Preview {
    ContentView()
}
