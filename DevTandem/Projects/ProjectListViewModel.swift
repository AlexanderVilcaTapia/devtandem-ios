//
//  ProjectListViewModel.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 2/12/26.
//

import Foundation
import Observation

/// Lista de proyectos en vivo para una consulta (la usan los tres roles).
/// La vista llama a `load()` desde `.task(id: reloadToken)`: al salir de la pantalla la tarea se cancela,
/// el `AsyncStream` termina y el repositorio quita el listener de Firebase.
@MainActor
@Observable
final class ProjectListViewModel {

    enum State: Equatable {
        case loading
        case empty
        case failed(ProjectError)
        case loaded([Project])
    }

    private(set) var state: State = .loading
    /// Cambia al pedir "Reintentar": la vista vuelve a iniciar `load()`.
    private(set) var reloadToken = 0

    let query: ProjectQuery
    @ObservationIgnored private let repository: ProjectRepository

    init(repository: ProjectRepository, query: ProjectQuery) {
        self.repository = repository
        self.query = query
    }

    /// Proyectos cargados (vacío mientras carga o si falló).
    var projects: [Project] {
        if case .loaded(let projects) = state { return projects }
        return []
    }

    /// Cantidad de proyectos, solo si la lista ya respondió: nil mientras carga o si falló
    /// (así ninguna cifra muestra un cero que no es real).
    var loadedCount: Int? {
        switch state {
        case .empty: return 0
        case .loaded(let projects): return projects.count
        case .loading, .failed: return nil
        }
    }

    /// true si llegó al límite de la consulta: puede haber más proyectos que no se pidieron.
    var reachedLimit: Bool {
        (query.limitToFirst).map { projects.count >= $0 } ?? false
    }

    /// Escucha la lista hasta que la tarea se cancele o Firebase cancele el listener.
    func load() async {
        state = .loading
        for await event in repository.projects(matching: query) {
            switch event {
            case .loaded(let projects):
                state = projects.isEmpty ? .empty : .loaded(projects)
            case .failed(let error):
                state = .failed(ProjectError.from(error))
            }
        }
    }

    func retry() {
        reloadToken += 1
    }
}
