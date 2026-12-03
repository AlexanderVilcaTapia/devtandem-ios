//
//  TakeProjectViewModel.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 2/12/26.
//

import Foundation
import Observation

/// El junior toma un proyecto evaluado. Solo puede si comparte al menos una tecnología con el stack.
@MainActor
@Observable
final class TakeProjectViewModel {

    let project: Project
    /// Muestra la confirmación "¿Tomar este proyecto?".
    var isConfirming = false
    private(set) var isSaving = false
    private(set) var errorMessage: String?
    /// true cuando el proyecto quedó tomado.
    private(set) var didTake = false

    @ObservationIgnored private let repository: ProjectRepository
    @ObservationIgnored private let accountService: AccountService
    @ObservationIgnored private let juniorName: String
    @ObservationIgnored private let juniorTechnologies: [String]

    init(
        project: Project,
        repository: ProjectRepository,
        accountService: AccountService,
        juniorName: String,
        juniorTechnologies: [String]
    ) {
        self.project = project
        self.repository = repository
        self.accountService = accountService
        self.juniorName = juniorName
        self.juniorTechnologies = juniorTechnologies
    }

    /// Tecnologías del stack que también están en el perfil del junior.
    var matches: [Technology] {
        project.record.sharedTechnologies(with: juniorTechnologies)
    }

    var canTake: Bool {
        project.status == .evaluated && !matches.isEmpty && !isSaving && !didTake
    }

    /// Motivo por el que no se puede tomar, para mostrarlo junto al botón deshabilitado.
    var blockedReason: String? {
        if didTake { return nil }
        if project.status != .evaluated { return "Este proyecto ya no está disponible para tomar." }
        if matches.isEmpty { return "Ninguna tecnología de tu perfil coincide con este proyecto." }
        return nil
    }

    func requestTake() {
        guard canTake else { return }
        errorMessage = nil
        isConfirming = true
    }

    func take() async {
        guard canTake else { return }
        errorMessage = nil

        guard let uid = accountService.currentUserID else {
            errorMessage = ProjectError.sessionMissing.errorDescription
            return
        }

        isSaving = true
        do throws(RemoteDataError) {
            try await repository.take(projectId: project.id, juniorId: uid, juniorName: juniorName)
            isSaving = false
            didTake = true
        } catch {
            isSaving = false
            errorMessage = ProjectError.fromTaking(error).errorDescription
        }
    }
}
