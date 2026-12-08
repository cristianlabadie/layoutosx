import AppIntents
import SwiftUI
import WidgetKit

// MARK: - Datos

struct LayoutEntry: TimelineEntry {
    let date: Date
    let current: String
    let profiles: [Profile]
    let error: String?

    var currentProfile: Profile? { profiles.first { $0.name == current } }
}

struct LayoutProvider: TimelineProvider {
    func placeholder(in context: Context) -> LayoutEntry {
        LayoutEntry(date: .now, current: SampleData.response.current, profiles: SampleData.response.profiles, error: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (LayoutEntry) -> Void) {
        if context.isPreview {
            completion(placeholder(in: context))
        } else {
            Task { completion(await load()) }
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<LayoutEntry>) -> Void) {
        Task {
            let entry = await load()
            // Al tocar un botón el widget se recarga solo; esto es por si cambias el perfil desde el Mac.
            completion(Timeline(entries: [entry], policy: .after(.now.addingTimeInterval(15 * 60))))
        }
    }

    private func load() async -> LayoutEntry {
        do {
            let r = try await LayoutClient.profiles()
            return LayoutEntry(date: .now, current: r.current, profiles: r.profiles, error: nil)
        } catch {
            return LayoutEntry(date: .now, current: "", profiles: [], error: "Mac sin conexión")
        }
    }
}

// MARK: - Vistas

struct LayoutWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: LayoutEntry

    var body: some View {
        switch family {
        case .systemMedium: MediumView(entry: entry)
        case .accessoryRectangular: RectangularView(entry: entry)
        default: SmallView(entry: entry)
        }
    }
}

/// Pequeño: es el que usa StandBy. Dibujo del perfil activo, su nombre y botón para alternar.
private struct SmallView: View {
    let entry: LayoutEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "display.2")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Text("Pantallas")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }

            if let profile = entry.currentProfile {
                // invalidatableContent: mientras corre el cambio, iOS atenúa esto hasta que llega el perfil nuevo.
                ScreensView(screens: profile.screens, lineWidth: 1.6)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .widgetAccentable()
                    .invalidatableContent()
                Text(profile.name)
                    .font(.headline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .invalidatableContent()
            } else {
                Spacer(minLength: 0)
                Text(entry.error ?? "Sin perfil activo")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }

            Button(intent: ToggleLayoutIntent()) {
                Label("Alternar", systemImage: "rectangle.2.swap")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .controlSize(.small)
            .widgetAccentable()
        }
    }
}

/// Mediano: un botón por perfil (hasta 3), cada uno con su dibujo. El activo queda resaltado.
private struct MediumView: View {
    let entry: LayoutEntry

    var body: some View {
        if entry.profiles.isEmpty {
            VStack(spacing: 6) {
                Image(systemName: "display.2").font(.title2)
                Text(entry.error ?? "Sin perfiles guardados")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            HStack(spacing: 10) {
                ForEach(entry.profiles.prefix(3)) { profile in
                    let active = profile.name == entry.current
                    Button(intent: ApplyProfileIntent(profile: profile.name)) {
                        VStack(spacing: 8) {
                            ScreensView(screens: profile.screens, lineWidth: 1.4)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .widgetAccentable()
                            HStack(spacing: 4) {
                                if active {
                                    Circle().fill(.green).frame(width: 6, height: 6)
                                }
                                Text(profile.name)
                                    .font(.subheadline.weight(active ? .semibold : .medium))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                            }
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(Color.primary.opacity(active ? 0.14 : 0.05))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(active ? Color.accentColor : .clear, lineWidth: 1.5)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

/// Pantalla bloqueada: perfil activo y un toque para alternar.
private struct RectangularView: View {
    let entry: LayoutEntry

    var body: some View {
        Button(intent: ToggleLayoutIntent()) {
            HStack(spacing: 8) {
                if let profile = entry.currentProfile {
                    ScreensView(screens: profile.screens, lineWidth: 1.2)
                        .frame(width: 34, height: 26)
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text(entry.current.isEmpty ? "Pantallas" : entry.current)
                        .font(.headline)
                        .lineLimit(1)
                        .invalidatableContent()
                    Text("Tocar para alternar")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Widgets

struct LayoutWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "LayoutOsxWidget", provider: LayoutProvider()) { entry in
            LayoutWidgetView(entry: entry)
                // StandBy y la pantalla bloqueada ocultan el contenido "privado" de los widgets cuando
                // el iPhone deja de reconocerte. Aquí no hay nada privado: siempre mostrar todo.
                .privacySensitive(false)
                .unredacted()
                .containerBackground(for: .widget) {
                    LinearGradient(
                        colors: [Color(.secondarySystemBackground), Color(.systemBackground)],
                        startPoint: .top, endPoint: .bottom
                    )
                }
        }
        .configurationDisplayName("Pantallas del Mac")
        .description("Muestra el perfil activo y alterna entre perfiles.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}

/// Botón para el Centro de Control, la pantalla bloqueada o el botón de Acción.
struct ToggleLayoutControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "LayoutOsxToggleControl") {
            ControlWidgetButton(action: ToggleLayoutIntent()) {
                Label("Alternar pantallas", systemImage: "rectangle.2.swap")
            }
        }
        .displayName("Alternar pantallas")
        .description("Pasa al siguiente perfil de pantallas del Mac.")
    }
}

@main
struct LayoutOsxWidgetBundle: WidgetBundle {
    var body: some Widget {
        LayoutWidget()
        ToggleLayoutControl()
    }
}

#Preview(as: .systemSmall) {
    LayoutWidget()
} timeline: {
    LayoutEntry(date: .now, current: "Focus", profiles: SampleData.response.profiles, error: nil)
    LayoutEntry(date: .now, current: "Chill", profiles: SampleData.response.profiles, error: nil)
}

#Preview(as: .systemMedium) {
    LayoutWidget()
} timeline: {
    LayoutEntry(date: .now, current: "Focus", profiles: SampleData.response.profiles, error: nil)
}
