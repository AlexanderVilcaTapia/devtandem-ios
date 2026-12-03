//
//  GitHubReposViewModel.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 2/12/26.
//

import Foundation
import Observation

/// Repositorios públicos de un perfil de GitHub: carga, error con "Reintentar" y lista.
@MainActor
@Observable
final class GitHubReposViewModel {

    enum State: Equatable {
        case loading
        case loaded([GitHubRepository])
        case failed(GitHubError)
    }

    private(set) var state: State = .loading
    /// Cambia al pedir "Reintentar": la vista vuelve a iniciar `load()`.
    private(set) var reloadToken = 0

    let profileURL: String
    @ObservationIgnored private let service: GitHubService

    init(profileURL: String, service: GitHubService = RESTGitHubService()) {
        self.profileURL = profileURL
        self.service = service
    }

    /// Usuario para el título (o el enlace tal cual si no es válido).
    var username: String {
        (try? RESTGitHubService.username(fromProfileURL: profileURL)) ?? profileURL
    }

    func load() async {
        state = .loading
        do throws(GitHubError) {
            let repositories = try await service.repositories(forProfileURL: profileURL, limit: 10)
            state = .loaded(repositories)
        } catch {
            // Si la vista se fue mientras cargaba, no importa: el estado ya no se muestra.
            state = .failed(error)
        }
    }

    func retry() {
        reloadToken += 1
    }
}
