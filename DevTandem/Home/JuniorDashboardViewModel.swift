//
//  JuniorDashboardViewModel.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 2/12/26.
//

import Foundation
import Observation

/// Cifras reales del Inicio del junior, con las mismas consultas de la pestaña "Proyectos":
/// - para ti: `ProjectQueries.juniorAvailable` (con senior asignado), los que comparten al menos una tecnología;
/// - mis postulaciones: su postulación en cada uno de esos proyectos (`application(forProject:juniorId:)`);
/// - en curso: `ProjectQueries.junior(uid:)` con estado `inProgress`;
/// - ganancia estimada: la parte del junior (`PriceBreakdown.junior`, 60 %) del precio de cada proyecto en curso.
/// Mientras una fuente carga o si falló, su cifra es nil: la vista nunca muestra un cero que no es real.
@MainActor
@Observable
final class JuniorDashboardViewModel {
    let available: ProjectListViewModel
    let mine: ProjectListViewModel
    let applications: OwnEntriesViewModel<Application>
    /// nil si no hay sesión: las consultas por uid no tienen sentido.
    let uid: String?

    init(repository: ProjectRepository, accountService: AccountService) {
        let uid = accountService.currentUserID
        self.uid = uid
        available = ProjectListViewModel(repository: repository, query: ProjectQueries.juniorAvailable)
        mine = ProjectListViewModel(repository: repository, query: ProjectQueries.junior(uid: uid ?? ""))
        applications = OwnEntriesViewModel { projectId in
            repository.application(forProject: projectId, juniorId: uid ?? "")
        }
    }

    // MARK: Cargas

    /// Ids de los proyectos con senior asignado, solo cuando la lista ya respondió.
    private var availableProjectIDs: [String] {
        available.loadedCount == nil ? [] : available.projects.map(\.id)
    }

    /// Identidad de la tarea de postulaciones: cambia si cambian los proyectos o al reintentar.
    var applicationsTaskID: String {
        "\(applications.reloadToken)|\(availableProjectIDs.joined(separator: ","))"
    }

    func loadApplications() async {
        await applications.load(projectIDs: availableProjectIDs)
    }

    // MARK: Estados

    var applicationsPhase: DashboardPhase {
        DashboardPhase.combined([available.phase, applications.phase])
    }

    var hasFailures: Bool {
        available.phase.isFailed || mine.phase.isFailed || applications.phase.isFailed
    }

    /// Reintenta solo lo que falló. Si falló la lista, las postulaciones se recargan solas al llegar.
    func retryFailed() {
        if available.phase.isFailed {
            available.retry()
        } else if applications.phase.isFailed {
            applications.retry()
        }
        if mine.phase.isFailed {
            mine.retry()
        }
    }

    func retryApplications() {
        if available.phase.isFailed {
            available.retry()
        } else {
            applications.retry()
        }
    }

    // MARK: Cifras

    /// Proyectos con senior asignado que comparten al menos una tecnología con el perfil,
    /// con más coincidencias primero (con el mismo número, se respeta el orden de la lista).
    /// El valor de cada entrada es la cantidad de coincidencias.
    func recommended(for technologies: [String]) -> [DashboardEntry<Int>]? {
        guard available.loadedCount != nil else { return nil }
        return available.projects
            .map { DashboardEntry(project: $0, value: $0.record.sharedTechnologies(with: technologies).count) }
            .filter { $0.value > 0 }
            .enumerated()
            .sorted { lhs, rhs in
                lhs.element.value != rhs.element.value ? lhs.element.value > rhs.element.value : lhs.offset < rhs.offset
            }
            .map(\.element)
    }

    var availableCount: Int? { available.loadedCount }

    /// Postulaciones del junior en proyectos que aún esperan que el senior elija.
    var pendingApplications: [DashboardEntry<Application>]? {
        guard available.loadedCount != nil, applications.state == .loaded else { return nil }
        return available.projects.compactMap { project in
            applications.entries[project.id].map { DashboardEntry(project: project, value: $0) }
        }
    }

    /// Proyectos en los que el senior eligió a este junior y que están en curso.
    var inProgress: [Project]? {
        guard mine.loadedCount != nil else { return nil }
        return mine.projects.filter { $0.status == .inProgress }
    }

    /// Suma de la parte del junior (60 %, `PriceBreakdown.junior`) de cada proyecto en curso.
    /// Cada proyecto se reparte por separado, igual que en su detalle.
    var estimatedEarnings: Int? {
        inProgress.map { projects in
            projects.reduce(0) { $0 + ($1.priceBreakdown?.junior ?? 0) }
        }
    }

    /// Suma de los precios de los proyectos en curso (base de la ganancia estimada).
    var inProgressTotalPrice: Int? {
        inProgress.map { projects in
            projects.reduce(0) { $0 + ($1.price ?? 0) }
        }
    }

    /// true si alguna lista llegó al límite de la consulta (las cifras cuentan como máximo ese número).
    var reachedLimit: Bool {
        available.reachedLimit || mine.reachedLimit
    }
}
