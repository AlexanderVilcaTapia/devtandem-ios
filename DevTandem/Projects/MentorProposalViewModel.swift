//
//  MentorProposalViewModel.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 2/12/26.
//

import Foundation
import Observation

/// La propuesta del senior para un proyecto, en vivo: si no envió ninguna, puede enviarla; si ya la envió,
/// puede editarla o retirarla mientras el proyecto esté abierto. Si el cliente la aceptó, es vinculante.
@MainActor
@Observable
final class MentorProposalViewModel {

    enum State: Equatable {
        case loading
        case none
        case sent(Proposal)
        case failed(ProjectError)
    }

    private(set) var state: State = .loading
    /// Cambia al pedir "Reintentar": la vista vuelve a iniciar `load()`.
    private(set) var reloadToken = 0
    /// Formulario abierto en la hoja (nueva propuesta o edición).
    var editor: ProposalEditorViewModel?
    /// Muestra la confirmación "¿Retirar tu propuesta?".
    var isConfirmingWithdrawal = false
    private(set) var isWithdrawing = false
    private(set) var errorMessage: String?
    /// Aviso tras enviar, editar o retirar.
    private(set) var notice: String?

    /// Versión en vivo del proyecto: la vista la actualiza cuando cambia (por ejemplo, al ser aceptada).
    var project: Project
    @ObservationIgnored private let repository: ProjectRepository
    @ObservationIgnored private let accountService: AccountService
    @ObservationIgnored private let mentorName: String

    init(project: Project, repository: ProjectRepository, accountService: AccountService, mentorName: String) {
        self.project = project
        self.repository = repository
        self.accountService = accountService
        self.mentorName = mentorName
    }

    var proposal: Proposal? {
        if case .sent(let proposal) = state { return proposal }
        return nil
    }

    /// true si el cliente aceptó la propuesta de este senior.
    var isAccepted: Bool {
        guard let uid = accountService.currentUserID else { return false }
        return project.mentorId == uid
    }

    /// Solo se envía, edita o retira mientras el proyecto recibe propuestas.
    var canChange: Bool {
        project.status == .open && !isWithdrawing && accountService.currentUserID != nil
    }

    /// Escucha la propuesta propia hasta que la tarea se cancele.
    func load() async {
        guard let uid = accountService.currentUserID else {
            state = .failed(.sessionMissing)
            return
        }
        state = .loading
        for await event in repository.proposal(forProject: project.id, mentorId: uid) {
            switch event {
            case .loaded(let proposal):
                state = proposal.map(State.sent) ?? .none
            case .failed(let error):
                state = .failed(ProjectError.from(error))
            }
        }
    }

    func retry() {
        reloadToken += 1
    }

    /// Abre el formulario: vacío si aún no hay propuesta, o con la propuesta enviada para editarla.
    func startEditing() {
        guard canChange else { return }
        errorMessage = nil
        notice = nil
        let wasNew = proposal == nil
        editor = ProposalEditorViewModel(
            project: project,
            existing: proposal,
            repository: repository,
            accountService: accountService,
            mentorName: mentorName
        ) { [weak self] in
            self?.editor = nil
            self?.notice = wasNew
                ? "Propuesta enviada. El cliente la verá junto a las demás."
                : "Propuesta actualizada."
        }
    }

    func requestWithdrawal() {
        guard canChange, proposal != nil else { return }
        errorMessage = nil
        isConfirmingWithdrawal = true
    }

    func withdraw() async {
        guard canChange, proposal != nil else { return }
        guard let uid = accountService.currentUserID else {
            errorMessage = ProjectError.sessionMissing.errorDescription
            return
        }
        isWithdrawing = true
        errorMessage = nil
        do throws(RemoteDataError) {
            try await repository.withdrawProposal(projectId: project.id, mentorId: uid)
            isWithdrawing = false
            notice = "Retiraste tu propuesta. Puedes enviar otra mientras el proyecto siga abierto."
        } catch {
            isWithdrawing = false
            errorMessage = ProjectError.fromProposalWrite(error, isAccepted: isAccepted).errorDescription
        }
    }
}
