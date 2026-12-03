//
//  MentorDashboardViewModel.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 2/12/26.
//

import Foundation
import Observation

/// Cifras reales del Inicio del senior, con las mismas consultas de la pestaña "Proyectos":
/// - abiertos: `ProjectQueries.mentorOpen`;
/// - propuestas enviadas: su propuesta en cada proyecto abierto (`proposal(forProject:mentorId:)`);
/// - asignados: `ProjectQueries.mentor(uid:)` (estados `evaluated` e `inProgress`);
/// - ganancia estimada: la parte del senior (`PriceBreakdown.senior`, 20 %) del precio de cada asignado.
/// Mientras una fuente carga o si falló, su cifra es nil: la vista nunca muestra un cero que no es real.
@MainActor
@Observable
final class MentorDashboardViewModel {
    let open: ProjectListViewModel
    let assigned: ProjectListViewModel
    let proposals: OwnEntriesViewModel<Proposal>
    /// nil si no hay sesión: las consultas por uid no tienen sentido.
    let uid: String?

    init(repository: ProjectRepository, accountService: AccountService) {
        let uid = accountService.currentUserID
        self.uid = uid
        open = ProjectListViewModel(repository: repository, query: ProjectQueries.mentorOpen)
        assigned = ProjectListViewModel(repository: repository, query: ProjectQueries.mentor(uid: uid ?? ""))
        proposals = OwnEntriesViewModel { projectId in
            repository.proposal(forProject: projectId, mentorId: uid ?? "")
        }
    }

    // MARK: Cargas

    /// Ids de los proyectos abiertos, solo cuando la lista ya respondió.
    private var openProjectIDs: [String] {
        open.loadedCount == nil ? [] : open.projects.map(\.id)
    }

    /// Identidad de la tarea de propuestas: cambia si cambian los abiertos o al reintentar.
    var proposalsTaskID: String {
        "\(proposals.reloadToken)|\(openProjectIDs.joined(separator: ","))"
    }

    func loadProposals() async {
        await proposals.load(projectIDs: openProjectIDs)
    }

    // MARK: Estados

    var proposalsPhase: DashboardPhase {
        DashboardPhase.combined([open.phase, proposals.phase])
    }

    var hasFailures: Bool {
        open.phase.isFailed || assigned.phase.isFailed || proposals.phase.isFailed
    }

    /// Reintenta solo lo que falló. Si fallaron los abiertos, las propuestas se recargan solas al llegar la lista.
    func retryFailed() {
        if open.phase.isFailed {
            open.retry()
        } else if proposals.phase.isFailed {
            proposals.retry()
        }
        if assigned.phase.isFailed {
            assigned.retry()
        }
    }

    func retryProposals() {
        if open.phase.isFailed {
            open.retry()
        } else {
            proposals.retry()
        }
    }

    // MARK: Cifras

    var openCount: Int? { open.loadedCount }

    /// Propuestas del senior en proyectos que siguen abiertos, en el orden de la lista.
    var sentProposals: [DashboardEntry<Proposal>]? {
        guard open.loadedCount != nil, proposals.state == .loaded else { return nil }
        return open.projects.compactMap { project in
            proposals.entries[project.id].map { DashboardEntry(project: project, value: $0) }
        }
    }

    var assignedCount: Int? { assigned.loadedCount }

    /// Asignados que esperan que el senior elija junior.
    var choosingJuniorCount: Int? {
        assigned.loadedCount == nil ? nil : assigned.projects.filter { $0.status == .evaluated }.count
    }

    /// Suma de la parte del senior (20 %, `PriceBreakdown.senior`) de cada proyecto asignado.
    /// Cada proyecto se reparte por separado, igual que en su detalle.
    var estimatedEarnings: Int? {
        guard assigned.loadedCount != nil else { return nil }
        return assigned.projects.reduce(0) { $0 + ($1.priceBreakdown?.senior ?? 0) }
    }

    /// Suma de los precios de los asignados (base de la ganancia estimada).
    var assignedTotalPrice: Int? {
        guard assigned.loadedCount != nil else { return nil }
        return assigned.projects.reduce(0) { $0 + ($1.price ?? 0) }
    }

    /// true si alguna lista llegó al límite de la consulta (las cifras cuentan como máximo ese número).
    var reachedLimit: Bool {
        open.reachedLimit || assigned.reachedLimit
    }
}
