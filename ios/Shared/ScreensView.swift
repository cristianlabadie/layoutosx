import SwiftUI

/// Dibujo en miniatura de una disposición de pantallas (mismo estilo que el ícono de la barra de menú).
struct ScreensView: View {
    let screens: [Screen]
    var lineWidth: CGFloat = 1.5

    var body: some View {
        GeometryReader { geo in
            let minX = screens.map(\.x).min() ?? 0
            let minY = screens.map(\.y).min() ?? 0
            let maxX = screens.map { $0.x + $0.width }.max() ?? 1
            let maxY = screens.map { $0.y + $0.height }.max() ?? 1
            let w = max(maxX - minX, 1)
            let h = max(maxY - minY, 1)
            let scale = min(geo.size.width / w, geo.size.height / h)
            let ox = (geo.size.width - w * scale) / 2
            let oy = (geo.size.height - h * scale) / 2
            let gap: CGFloat = 1.5

            ZStack(alignment: .topLeading) {
                ForEach(screens, id: \.self) { s in
                    let sw = max(s.width * scale - gap * 2, 4)
                    let sh = max(s.height * scale - gap * 2, 4)
                    let radius = max(min(sw, sh) * 0.12, 2)
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .fill(Color.primary.opacity(s.isMain ? 0.32 : 0.1))
                        .overlay(
                            RoundedRectangle(cornerRadius: radius, style: .continuous)
                                .strokeBorder(Color.primary, lineWidth: lineWidth)
                        )
                        .frame(width: sw, height: sh)
                        .offset(x: ox + (s.x - minX) * scale + gap, y: oy + (s.y - minY) * scale + gap)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
        .accessibilityHidden(true)
    }
}

extension Screen {
    /// Nombre corto para mostrar: "MacBook" para la pantalla integrada.
    var shortName: String {
        let n = name ?? "Pantalla"
        let builtIn = n.range(of: "built-?in|integrad|retina display|color lcd", options: [.regularExpression, .caseInsensitive]) != nil
        return builtIn ? "MacBook" : n
    }
}

enum SampleData {
    static let chill = Profile(name: "Chill", screens: [
        Screen(id: "A", name: "BenQ PD2706QN", width: 2560, height: 1440, x: 0, y: 0),
        Screen(id: "B", name: "Built-in Retina Display", width: 1512, height: 982, x: -1512, y: 532),
    ])
    static let focus = Profile(name: "Focus", screens: [
        Screen(id: "A", name: "BenQ PD2706QN", width: 2560, height: 1440, x: 0, y: 0),
        Screen(id: "B", name: "Built-in Retina Display", width: 1512, height: 982, x: 524, y: 1440),
    ])
    static let response = ProfilesResponse(current: "Focus", profiles: [chill, focus])
}
