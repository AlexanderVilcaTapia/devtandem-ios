//
//  GitHubService.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 2/12/26.
//

import Foundation
import OSLog

/// Repositorio público de GitHub, con los campos que muestra la app.
/// Campos de la respuesta de `GET /users/{username}/repos` (API REST de GitHub).
nonisolated struct GitHubRepository: Decodable, Identifiable, Equatable, Sendable {
    let id: Int
    let name: String
    let description: String?
    let language: String?
    let stargazersCount: Int
    let fork: Bool
    let htmlUrl: URL
    let updatedAt: Date?
}

/// Errores al consultar GitHub, con mensajes en español para la UI.
nonisolated enum GitHubError: Error, Equatable, LocalizedError {
    /// El enlace guardado no es un perfil de GitHub válido.
    case invalidUsername
    /// 404: el usuario no existe (o cambió de nombre).
    case userNotFound
    /// Límite de peticiones sin autenticar (60 por hora por IP). `resetAt` sale de `x-ratelimit-reset`.
    case rateLimited(resetAt: Date?)
    case offline
    case timeout
    /// La respuesta no tiene el formato esperado o llegó un código HTTP inesperado.
    case invalidResponse

    /// true si tiene sentido "Reintentar" (red, tiempo, límite o respuesta rara); no con un usuario inválido o inexistente.
    var isRetryable: Bool {
        switch self {
        case .invalidUsername, .userNotFound: return false
        case .rateLimited, .offline, .timeout, .invalidResponse: return true
        }
    }

    var errorDescription: String? {
        switch self {
        case .invalidUsername:
            return "El enlace de GitHub de este perfil no es válido."
        case .userNotFound:
            return "No existe un usuario de GitHub con ese nombre. Puede que lo haya cambiado."
        case .rateLimited(let resetAt):
            if let resetAt {
                let time = resetAt.formatted(.dateTime.hour().minute().locale(Locale(identifier: "es_PE")))
                return "GitHub limita las consultas sin cuenta a 60 por hora. Vuelve a intentarlo después de las \(time)."
            }
            return "GitHub limita las consultas sin cuenta a 60 por hora. Vuelve a intentarlo más tarde."
        case .offline:
            return "No hay conexión a internet. Revisa tu red e inténtalo de nuevo."
        case .timeout:
            return "GitHub tardó demasiado en responder. Inténtalo de nuevo."
        case .invalidResponse:
            return "GitHub respondió algo inesperado. Inténtalo de nuevo más tarde."
        }
    }
}

/// Consulta los repositorios públicos de un usuario de GitHub.
protocol GitHubService {
    /// Repositorios públicos del perfil, del más reciente al más antiguo (como máximo `limit`).
    /// `profileURL` es el enlace guardado en el perfil (`https://github.com/usuario`).
    func repositories(forProfileURL profileURL: String, limit: Int) async throws(GitHubError) -> [GitHubRepository]
}

/// Implementación con la API REST de GitHub, sin autenticación.
/// Cabeceras según la documentación oficial: `Accept: application/vnd.github+json`,
/// `X-GitHub-Api-Version: 2022-11-28` y un `User-Agent` (obligatorio: sin él, GitHub responde 403).
nonisolated struct RESTGitHubService: GitHubService, Sendable {
    static let apiVersion = "2022-11-28"
    static let userAgent = "DevTandem-iOS"
    static let timeout: TimeInterval = 15

    private let session: URLSession
    private let logger = Logger(subsystem: "DevTandem", category: "GitHub")

    init(session: URLSession = .shared) {
        self.session = session
    }

    /// Usuario de GitHub a partir del enlace guardado (que se valida con el mismo validador del registro).
    static func username(fromProfileURL profileURL: String) throws(GitHubError) -> String {
        let normalized: String
        do throws(ValidationError) {
            normalized = try FieldValidators.normalizedGitHubURL(profileURL)
        } catch {
            throw .invalidUsername
        }
        guard normalized.hasPrefix(FieldValidators.gitHubProfilePrefix) else { throw .invalidUsername }
        let username = String(normalized.dropFirst(FieldValidators.gitHubProfilePrefix.count))
        guard !username.isEmpty else { throw .invalidUsername }
        return username
    }

    func repositories(forProfileURL profileURL: String, limit: Int = 10) async throws(GitHubError) -> [GitHubRepository] {
        let username = try Self.username(fromProfileURL: profileURL)

        var components = URLComponents()
        components.scheme = "https"
        components.host = "api.github.com"
        components.path = "/users/\(username)/repos"
        components.queryItems = [
            URLQueryItem(name: "sort", value: "updated"),
            URLQueryItem(name: "per_page", value: String(min(max(limit, 1), 100)))
        ]
        guard let url = components.url else { throw .invalidUsername }

        var request = URLRequest(url: url, timeoutInterval: Self.timeout)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue(Self.apiVersion, forHTTPHeaderField: "X-GitHub-Api-Version")
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError {
            throw Self.map(error, logger: logger)
        } catch {
            logger.error("Fallo inesperado al consultar GitHub")
            throw .invalidResponse
        }

        guard let http = response as? HTTPURLResponse else { throw .invalidResponse }
        // Solo se registra el código HTTP: nunca el usuario ni el cuerpo de la respuesta.
        switch http.statusCode {
        case 200:
            break
        case 404:
            logger.info("GitHub respondió 404")
            throw .userNotFound
        case 403, 429:
            logger.error("GitHub rechazó la consulta (código \(http.statusCode, privacy: .public))")
            if http.value(forHTTPHeaderField: "x-ratelimit-remaining") == "0" || http.statusCode == 429 {
                let reset = http.value(forHTTPHeaderField: "x-ratelimit-reset")
                    .flatMap(TimeInterval.init)
                    .map { Date(timeIntervalSince1970: $0) }
                throw .rateLimited(resetAt: reset)
            }
            throw .invalidResponse
        default:
            logger.error("GitHub respondió un código inesperado (\(http.statusCode, privacy: .public))")
            throw .invalidResponse
        }

        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .iso8601
        do {
            return try decoder.decode([GitHubRepository].self, from: data)
        } catch {
            logger.error("La respuesta de GitHub no tiene el formato esperado")
            throw .invalidResponse
        }
    }

    private static func map(_ error: URLError, logger: Logger) -> GitHubError {
        switch error.code {
        case .timedOut:
            logger.error("La consulta a GitHub superó el tiempo máximo")
            return .timeout
        case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed:
            logger.error("Sin conexión al consultar GitHub (código \(error.code.rawValue, privacy: .public))")
            return .offline
        default:
            logger.error("Error de red al consultar GitHub (código \(error.code.rawValue, privacy: .public))")
            return .invalidResponse
        }
    }
}
