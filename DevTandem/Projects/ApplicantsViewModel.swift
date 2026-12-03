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
    /// Junior elegido en esta pantalla.
    private(set) var chosenName: String?

    /// Versión en vivo del proyecto: la vista la actualiza cuando cambia.
    var project: Project
    @ObservationIgnored private let repository: ProjectRepository

    init(project: Project, repository: ProjectRepository) {
        self.project = project
        self.repository = repository
    }

    var applications: [Application] {
        if case .loaded(let applications) = state { return applications }
        return []
    }

    /// Tecnologías del postulante que están en el stack del proyecto.
    func matches(for application: Application) -> [Technology] {
        project.record.sharedTechnologies(with: application.snapshot.technologies)
    }

    var canSelect: Bool {
        project.status == .evaluated && selectingJuniorID == nil && chosenName == nil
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
            chosenName = application.juniorName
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
