//
//  OwnEntriesViewModel.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 2/12/26.
//

import Foundation
import Observation

/// Lo que el usuario guardó en cada proyecto de una lista, en vivo: la propuesta del senior
/// (`/proposals/{projectId}/{uid}`) o la postulación del junior (`/applications/{projectId}/{uid}`).
///
/// No hay una consulta "mis propuestas" ni "mis postulaciones": las reglas solo dejan leer el nodo propio
/// dentro de cada proyecto. Por eso se escucha ese nodo en cada proyecto de la lista (como máximo
/// `ProjectQueries.maximumResults`), con la misma lectura que ya usa el detalle del proyecto.
/// La vista llama a `load(projectIDs:)` desde `.task(id:)`: al cancelarse la tarea, terminan todos los listeners.
@MainActor
@Observable
final class OwnEntriesViewModel<Value: Equatable & Sendable> {

    enum State: Equatable {
        case loading
        case loaded
        case failed(ProjectError)
    }

    private(set) var state: State = .loading
    /// Por id de proyecto, lo que guardó el usuario. Los proyectos sin nada guardado no aparecen.
    private(set) var entries: [String: Value] = [:]
    /// Cambia al pedir "Reintentar": la vista vuelve a iniciar `load(projectIDs:)`.
    private(set) var reloadToken = 0

    @ObservationIgnored private let stream: (String) -> AsyncStream<LiveEvent<Value?>>
    /// Proyectos que todavía no respondieron por primera vez.
    @ObservationIgnored private var pending: Set<String> = []

    /// `stream` devuelve el listener del nodo propio dentro de un proyecto.
    init(stream: @escaping (String) -> AsyncStream<LiveEvent<Value?>>) {
        self.stream = stream
    }

    /// Escucha el nodo propio en cada proyecto hasta que la tarea se cancele.
    /// El estado pasa a `loaded` cuando todos respondieron al menos una vez: antes, cualquier conteo sería parcial.
    func load(projectIDs: [String]) async {
        entries = [:]
        pending = Set(projectIDs)
        guard !projectIDs.isEmpty else {
            state = .loaded
            return
        }
        state = .loading
        await withTaskGroup(of: Void.self) { group in
            for projectID in projectIDs {
                let events = stream(projectID)
                group.addTask { @MainActor [weak self] in
                    for await event in events {
                        self?.receive(event, projectID: projectID)
                    }
                }
            }
        }
    }

    func retry() {
        reloadToken += 1
    }

    private func receive(_ event: LiveEvent<Value?>, projectID: String) {
        switch event {
        case .loaded(let value):
            entries[projectID] = value
            pending.remove(projectID)
            if pending.isEmpty, state == .loading {
                state = .loaded
            }
        case .failed(let error):
            state = .failed(ProjectError.from(error))
        }
    }
}
