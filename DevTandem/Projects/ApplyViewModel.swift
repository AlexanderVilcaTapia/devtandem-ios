//
//  ApplyViewModel.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 2/12/26.
//

import Foundation
import Observation

/// Postulación del junior a un proyecto con senior asignado, en vivo: postular (con un mensaje opcional),
/// ver que ya postuló y retirarse mientras el senior no elija. La app exige al menos una tecnología
/// en común con el stack (las reglas no pueden comprobarlo).
@MainActor
@Observable
final class ApplyViewModel {

    enum State: Equatable {
        case loading
        case none
        case applied(Application)
        case failed(ProjectError)
    }

    private(set) var state: State = .loading
    /// Cambia al pedir "Reintentar": la vista vuelve a iniciar `load()`.
    private(set) var reloadToken = 0
    /// Mensaje opcional para el senior.
    var message = ""
    var isConfirmingWithdrawal = false
    private(set) var isSaving = false
    private(set) var errorMessage: String?
    private(set) var notice: String?

    /// Proyecto en vivo (listener del detalle): si el senior elige, todo se actualiza y se bloquea solo.
    let liveProject: LiveProjectViewModel
    @ObservationIgnored private let repository: ProjectRepository
    @ObservationIgnored private let accountService: AccountService
    @ObservationIgnored private let juniorName: String
    @ObservationIgnored private let junior: JuniorProfile

    init(liveProject: LiveProjectViewModel, repository: ProjectRepository, accountService: AccountService, juniorName: String, junior: JuniorProfile) {
        self.liveProject = liveProject
        self.repository = repository
        self.accountService = accountService
        self.juniorName = juniorName
        self.junior = junior
    }

    var project: Project { liveProject.project }

    /// Tecnologías del stack que también están en el perfil del junior.
    var matches: [Technology] {
        project.record.sharedTechnologies(with: junior.technologies)
    }

    /// Tecnologías del perfil guardadas como texto libre (perfiles anteriores al banco).
    /// Las reglas exigen que el snapshot sea igual al perfil, así que con estas la postulación fallaría.
    var outdatedTechnologies: [String] {
        junior.technologies.filter { TechnologyBank.technology(id: $0) == nil }
    }

    var application: Application? {
        if case .applied(let application) = state { return application }
        return nil
    }

    /// true si el senior eligió a este junior.
    var isChosen: Bool {
        guard let uid = accountService.currentUserID else { return false }
        return project.juniorId == uid
    }

    /// true si el proyecto sigue esperando junior, confirmado en vivo.
    private var isWaitingForJunior: Bool {
        liveProject.isLive && project.status == .evaluated && project.juniorId == nil
    }

    var canApply: Bool {
        isWaitingForJunior && blockedReason == nil && state == .none && !isSaving
    }

    var canWithdraw: Bool {
        isWaitingForJunior && application != nil && !isSaving
    }

    /// Por qué ya no se puede postular ni retirarse: el estado no está confirmado o el senior ya eligió.
    var stateLockReason: String? {
        if isChosen { return nil }
        if let reason = liveProject.blockedReason { return reason }
        if project.status != .evaluated || project.juniorId != nil { return LiveProjectViewModel.closedForJunior }
        return nil
    }

    /// El estado cambió: si había una confirmación abierta y ya no se puede retirar, se cierra.
    func stateChanged() {
        if !canWithdraw && !isSaving {
            isConfirmingWithdrawal = false
        }
    }

    /// Motivo por el que no se puede postular, para mostrarlo junto al botón deshabilitado.
    var blockedReason: String? {
        if let reason = stateLockReason { return reason }
        if !outdatedTechnologies.isEmpty { return ProjectError.profileNeedsUpdate.errorDescription }
        if matches.isEmpty { return "Ninguna tecnología de tu perfil coincide con el stack de este proyecto." }
        return nil
    }

    /// Escucha la postulación propia hasta que la tarea se cancele.
    func load() async {
        guard let uid = accountService.currentUserID else {
            state = .failed(.sessionMissing)
            return
        }
        state = .loading
        for await event in repository.application(forProject: project.id, juniorId: uid) {
            switch event {
            case .loaded(let application):
                state = application.map(State.applied) ?? .none
            case .failed(let error):
                state = .failed(ProjectError.from(error))
            }
        }
    }

    func retry() {
        reloadToken += 1
    }

    func apply() async {
        guard !isSaving, state == .none else { return }
        errorMessage = nil
        notice = nil
        // Se revisa antes de enviar: sin esto, las reglas responderían permission_denied sin explicación.
        guard outdatedTechnologies.isEmpty else {
            errorMessage = ProjectError.profileNeedsUpdate.errorDescription
            return
        }
        if let blockedReason {
            errorMessage = blockedReason
            return
        }

        var errors: [ProjectValidationError] = []
        let validMessage = ProjectValidator.validateMessage(
            message,
            required: false,
            maximum: ProjectLimits.maximumApplicationMessageLength,
            errors: &errors
        )
        guard let validMessage else {
            errorMessage = errors.first?.errorDescription
            return
        }

        guard let uid = accountService.currentUserID else {
            errorMessage = ProjectError.sessionMissing.errorDescription
            return
        }

        isSaving = true
        // La fecha es provisional: el repositorio pone la hora del servidor.
        let record = ApplicationRecord(
            juniorName: juniorName,
            message: validMessage.isEmpty ? nil : validMessage,
            snapshot: ApplicationSnapshot(
                technologies: junior.technologies,
                experience: junior.experience,
                github: junior.githubURL
            ),
            createdAt: Date()
        )
        do throws(RemoteDataError) {
            try await repository.apply(record, projectId: project.id, juniorId: uid)
            isSaving = false
            message = ""
            notice = "Postulaste. El senior verá tu perfil junto a los demás postulantes."
        } catch {
            isSaving = false
            errorMessage = ProjectError.fromApplying(error).errorDescription
        }
    }

    func requestWithdrawal() {
        guard canWithdraw else { return }
        errorMessage = nil
        isConfirmingWithdrawal = true
    }

    func withdraw() async {
        guard canWithdraw else { return }
        guard let uid = accountService.currentUserID else {
            errorMessage = ProjectError.sessionMissing.errorDescription
            return
        }
        isSaving = true
        errorMessage = nil
        do throws(RemoteDataError) {
            try await repository.withdrawApplication(projectId: project.id, juniorId: uid)
            isSaving = false
            notice = "Retiraste tu postulación."
        } catch {
            isSaving = false
            errorMessage = ProjectError.fromApplying(error).errorDescription
        }
    }
}
