//
//  ApplicantsViewModel.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 2/12/26.
//

import Foundation
import Observation

/// Postulantes de un proyecto en vivo, para el senior asignado: primero los que comparten más tecnologías
/// con el stack. "Elegir" pide confirmación y pasa el proyecto a `inProgress` con el junior elegido.
@MainActor
@Observable
final class ApplicantsViewModel {

    enum State: Equatable {
        case loading
        case failed(ProjectError)
        case loaded([Application])
    }

    private(set) var state: State = .loading
    /// Cambia al pedir "Reintentar": la vista vuelve a iniciar `load()`.
    private(set) var reloadToken = 0
    /// Postulante elegido, pendiente de confirmar.
    var pendingSelection: Application?
    private(set) var selectingJuniorID: String?
    private(set) var errorMessage: String?
    /// Junior elegido en esta pantalla, mientras llega el proyecto actualizado.
    private var selectedHere: Application?

    /// Proyecto en vivo (listener del detalle): el junior elegido sale de aquí, aunque se haya elegido en otro dispositivo.
    let liveProject: LiveProjectViewModel
    @ObservationIgnored private let repository: ProjectRepository

    init(liveProject: LiveProjectViewModel, repository: ProjectRepository) {
        self.liveProject = liveProject
        self.repository = repository
    }

    var project: Project { liveProject.project }

    /// Nombre del junior elegido (nil si aún no se elige).
    var chosenName: String? {
        project.juniorName ?? selectedHere?.juniorName
    }

    /// Id del junior elegido (nil si aún no se elige).
    var chosenJuniorID: String? {
        project.juniorId ?? selectedHere?.juniorId
    }

    var applications: [Application] {
        if case .loaded(let applications) = state { return applications }
        return []
    }

    /// Tecnologías del postulante que están en el stack del proyecto.
    func matches(for application: Application) -> [Technology] {
        project.record.sharedTechnologies(with: application.snapshot.technologies)
    }

    /// Solo se elige con el proyecto esperando junior, confirmado en vivo, y sin otra elección en curso.
    var canSelect: Bool {
        liveProject.isLive && project.status == .evaluated && chosenJuniorID == nil && selectingJuniorID == nil
    }

    /// Por qué no se puede elegir, si aún no hay junior elegido (si lo hay, la vista muestra quién).
    var lockReason: String? {
        guard chosenJuniorID == nil else { return nil }
        if let reason = liveProject.blockedReason { return reason }
        if project.status != .evaluated { return "El proyecto ya no espera junior." }
        return nil
    }

    /// El estado cambió: si había una confirmación abierta y ya no se puede elegir, se cierra.
    func stateChanged() {
        if !canSelect && selectingJuniorID == nil {
            pendingSelection = nil
        }
    }

    /// Escucha las postulaciones hasta que la tarea se cancele o Firebase cancele el listener.
    func load() async {
        state = .loading
        for await event in repository.applications(forProject: project.id) {
            switch event {
            case .loaded(let applications):
                state = .loaded(sorted(applications))
                // Si el postulante pendiente se retiró, la confirmación ya no tiene sentido.
                if let pending = pendingSelection, !applications.contains(where: { $0.id == pending.id }) {
                    pendingSelection = nil
                    errorMessage = "\(pending.juniorName) retiró su postulación."
                }
            case .failed(let error):
                state = .failed(ProjectError.from(error))
            }
        }
    }

    func retry() {
        reloadToken += 1
    }

    func requestSelection(of application: Application) {
        guard canSelect else { return }
        errorMessage = nil
        pendingSelection = application
    }

    func select(_ application: Application) async {
        guard canSelect else { return }
        pendingSelection = nil
        errorMessage = nil
        selectingJuniorID = application.juniorId
        do throws(RemoteDataError) {
            try await repository.selectJunior(application)
            selectingJuniorID = nil
            selectedHere = application
        } catch {
            selectingJuniorID = nil
            errorMessage = ProjectError.fromSelecting(error).errorDescription
        }
    }

    /// Más tecnologías en común primero; a igual cantidad, quien postuló antes.
    private func sorted(_ applications: [Application]) -> [Application] {
        applications.sorted { first, second in
            let firstMatches = matches(for: first).count
            let secondMatches = matches(for: second).count
            if firstMatches != secondMatches { return firstMatches > secondMatches }
            return first.createdAt < second.createdAt
        }
    }
}
