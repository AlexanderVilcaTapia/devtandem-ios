//
//  ProposalComparisonViewModel.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 2/12/26.
//

import Foundation
import Observation

/// Propuestas de un proyecto en vivo, de la más barata a la más cara, para que el cliente las compare
/// y acepte una. También la usa la tarjeta del proyecto para mostrar cuántas hay.
@MainActor
@Observable
final class ProposalComparisonViewModel {

    enum State: Equatable {
        case loading
        case failed(ProjectError)
        case loaded([Proposal])
    }

    private(set) var state: State = .loading
    /// Cambia al pedir "Reintentar": la vista vuelve a iniciar `load()`.
    private(set) var reloadToken = 0
    /// Propuesta elegida, pendiente de confirmar en la alerta de "es vinculante".
    var pendingAcceptance: Proposal?
    /// Senior de la propuesta que se está aceptando (para el indicador de progreso).
    private(set) var acceptingMentorID: String?
    private(set) var errorMessage: String?
    /// Senior de la propuesta aceptada en esta pantalla.
    private(set) var acceptedMentorName: String?

    /// Proyecto en vivo del detalle. nil en la tarjeta, que solo cuenta propuestas (y nunca acepta).
    let liveProject: LiveProjectViewModel?
    @ObservationIgnored private let initialProject: Project
    @ObservationIgnored private let repository: ProjectRepository

    init(project: Project, liveProject: LiveProjectViewModel? = nil, repository: ProjectRepository) {
        self.initialProject = project
        self.liveProject = liveProject
        self.repository = repository
    }

    var project: Project { liveProject?.project ?? initialProject }

    var proposals: [Proposal] {
        if case .loaded(let proposals) = state { return proposals }
        return []
    }

    /// Texto para la tarjeta: "Sin propuestas", "1 propuesta", "3 propuestas".
    var countText: String? {
        guard case .loaded(let proposals) = state else { return nil }
        switch proposals.count {
        case 0: return "Sin propuestas aún"
        case 1: return "1 propuesta"
        default: return "\(proposals.count) propuestas"
        }
    }

    /// Solo se acepta mientras el proyecto está abierto (confirmado en vivo) y no hay otra aceptación en curso.
    var canAccept: Bool {
        (liveProject?.isLive ?? false) && project.status == .open && acceptingMentorID == nil && acceptedMentorName == nil
    }

    /// Por qué no se puede aceptar (nil si se puede, si se está comprobando o si se aceptó aquí).
    var lockReason: String? {
        guard acceptedMentorName == nil else { return nil }
        if let reason = liveProject?.blockedReason { return reason }
        if project.status != .open { return "Este proyecto ya tiene senior asignado: ya no se pueden aceptar propuestas." }
        return nil
    }

    /// true si el proyecto dejó de estar abierto sin que se aceptara en esta pantalla
    /// (por ejemplo, desde otro dispositivo): la vista vuelve al detalle con el estado nuevo.
    var shouldReturnToDetail: Bool {
        project.status != .open && acceptedMentorName == nil && acceptingMentorID == nil
    }

    /// El estado cambió: si la alerta "¿Aceptar esta propuesta?" estaba abierta y ya no se puede aceptar, se cierra.
    func stateChanged() {
        if !canAccept && acceptingMentorID == nil {
            pendingAcceptance = nil
        }
    }

    /// Escucha las propuestas hasta que la tarea se cancele o Firebase cancele el listener.
    func load() async {
        state = .loading
        for await event in repository.proposals(forProject: project.id) {
            switch event {
            case .loaded(let proposals):
                state = .loaded(proposals)
                // Si la propuesta pendiente cambió o se retiró, la alerta mostraría datos viejos.
                if let pending = pendingAcceptance, !proposals.contains(pending) {
                    pendingAcceptance = nil
                    errorMessage = ProjectError.proposalChanged.errorDescription
                }
            case .failed(let error):
                state = .failed(ProjectError.from(error))
            }
        }
    }

    func retry() {
        reloadToken += 1
    }

    /// Pide confirmación antes de aceptar: la propuesta aceptada es vinculante.
    func requestAcceptance(of proposal: Proposal) {
        guard canAccept else { return }
        errorMessage = nil
        pendingAcceptance = proposal
    }

    func accept(_ proposal: Proposal) async {
        guard canAccept else { return }
        pendingAcceptance = nil
        errorMessage = nil
        acceptingMentorID = proposal.mentorId
        do throws(RemoteDataError) {
            try await repository.acceptProposal(proposal)
            acceptingMentorID = nil
            acceptedMentorName = proposal.mentorName
        } catch {
            acceptingMentorID = nil
            errorMessage = ProjectError.fromAccepting(error).errorDescription
        }
    }
}
