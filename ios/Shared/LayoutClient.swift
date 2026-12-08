import Foundation

// Modelos que devuelve GET /api/profiles del servidor de Hammerspoon.
struct Screen: Decodable, Hashable {
    let id: String
    let name: String?
    let width: Double
    let height: Double
    let x: Double
    let y: Double

    /// La pantalla principal (la que tiene la barra de menú) está siempre en el origen (0,0).
    var isMain: Bool { x == 0 && y == 0 }
}

struct Profile: Decodable, Hashable, Identifiable {
    let name: String
    let screens: [Screen]
    var id: String { name }

    enum CodingKeys: String, CodingKey { case name, screens }

    init(name: String, screens: [Screen]) {
        self.name = name
        self.screens = screens
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        // hs.json codifica una lista vacía como {}: la tratamos como lista vacía.
        screens = (try? c.decode([Screen].self, forKey: .screens)) ?? []
    }
}

struct ProfilesResponse: Decodable {
    let current: String
    let profiles: [Profile]

    enum CodingKeys: String, CodingKey { case current, profiles }

    init(current: String, profiles: [Profile]) {
        self.current = current
        self.profiles = profiles
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        current = (try? c.decode(String.self, forKey: .current)) ?? ""
        profiles = (try? c.decode([Profile].self, forKey: .profiles)) ?? []
    }

    var currentProfile: Profile? { profiles.first { $0.name == current } }
}

struct ActionResult: Decodable {
    let ok: Bool
    let message: String?
}

enum LayoutError: LocalizedError {
    case server(String)
    case unreachable
    case notFound

    var errorDescription: String? {
        switch self {
        case .server(let message): return message
        case .unreachable: return "No pude conectar con el Mac. ¿Está despierto y en la misma red?"
        case .notFound: return "El Mac no conoce esa acción. Recarga Hammerspoon (Reload Config)."
        }
    }
}

/// Cliente HTTP del servidor de LayoutOsx en el Mac. La dirección y el token vienen de Config.swift,
/// que genera ios/configure.sh.
enum LayoutClient {
    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 6
        config.timeoutIntervalForResource = 10
        config.waitsForConnectivity = false
        return URLSession(configuration: config)
    }()

    private static func url(_ path: String) -> URL {
        URL(string: "\(Config.baseURL)\(path)?token=\(Config.token)")!
    }

    static func profiles() async throws -> ProfilesResponse {
        do {
            let (data, response) = try await session.data(from: url("/api/profiles"))
            if let http = response as? HTTPURLResponse, http.statusCode == 401 {
                throw LayoutError.server("Token inválido. Vuelve a correr ios/configure.sh.")
            }
            return try JSONDecoder().decode(ProfilesResponse.self, from: data)
        } catch let error as LayoutError {
            throw error
        } catch {
            throw LayoutError.unreachable
        }
    }

    @discardableResult
    static func toggle() async throws -> String {
        do {
            return try await post("/api/toggle")
        } catch LayoutError.notFound {
            // Servidor antiguo (Hammerspoon sin recargar): usa la ruta simple, que responde sin esperar.
            var request = URLRequest(url: url("/toggle"))
            request.httpMethod = "GET"
            let (_, response) = try await send(request)
            guard (response as? HTTPURLResponse)?.statusCode == 202 else { throw LayoutError.server("El Mac no pudo alternar") }
            return "Alternando…"
        }
    }

    @discardableResult
    static func apply(_ profile: String) async throws -> String { try await post("/api/apply/\(profile)") }

    private static func send(_ request: URLRequest) async throws -> (Data, URLResponse) {
        do {
            return try await session.data(for: request)
        } catch {
            throw LayoutError.unreachable
        }
    }

    private static func post(_ path: String) async throws -> String {
        var request = URLRequest(url: url(path))
        request.httpMethod = "POST"
        let (data, response) = try await send(request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 { throw LayoutError.server("Token inválido. Vuelve a correr ios/configure.sh.") }
        if status == 404, (try? JSONDecoder().decode(ActionResult.self, from: data))?.message == "ruta desconocida" {
            throw LayoutError.notFound
        }
        guard let result = try? JSONDecoder().decode(ActionResult.self, from: data) else {
            throw LayoutError.server("Respuesta inesperada del Mac")
        }
        guard result.ok else { throw LayoutError.server(result.message ?? "Error") }
        return result.message ?? "Listo"
    }
}
