//
//  EvaluateProjectViewModel.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 2/12/26.
//

import Foundation
import Observation

/// El mentor se asigna un proyecto abierto y define su stack con `TechnologyPicker`.
/// Valida con `ProjectValidator.validateTechStack` y guarda con `ProjectRepository.evaluate`.
@MainActor
@Observable
final class EvaluateProjectViewModel {

    let project: Project
    /// Ids elegidos en el selector.
    var selection: [String] = []
    /// Muestra la confirmación "¿Asignarte este proyecto?".
    var isConfirming = false
    private(set) var isSaving = false
    private(set) var errorMessage: String?
    /// true cuando la evaluación se guardó.
    private(set) var didEvaluate = false

    @ObservationIgnored private let repository: ProjectRepository
    @ObservationIgnored private let accountService: AccountService
    @ObservationIgnored private let mentorName: String

    init(project: Project, repository: ProjectRepository, accountService: AccountService, mentorName: String) {
        self.project = project
        self.repository = repository
        self.accountService = accountService
        self.mentorName = mentorName
    }

    /// Solo un proyecto abierto se puede evaluar.
    var canEvaluate: Bool {
        project.status == .open && !isSaving && !didEvaluate
    }

    /// Valida el stack y, si está bien, pide confirmación.
    func requestEvaluation() {
        guard canEvaluate else { return }
        do throws(ProjectValidationError) {
            _ = try ProjectValidator.validateTechStack(selection)
        } catch {
            errorMessage = error.errorDescription
            return
        }
        errorMessage = nil
        isConfirming = true
    }

    func evaluate() async {
        guard canEvaluate else { return }
        errorMessage = nil

        let techStack: [String]
        do throws(ProjectValidationError) {
            techStack = try ProjectValidator.validateTechStack(selection)
        } catch {
            errorMessage = error.errorDescription
            return
        }

        guard let uid = accountService.currentUserID else {
            errorMessage = ProjectError.sessionMissing.errorDescription
            return
        }

        isSaving = true
        do throws(RemoteDataError) {
            try await repository.evaluate(projectId: project.id, mentorId: uid, mentorName: mentorName, techStack: techStack)
            isSaving = false
            didEvaluate = true
        } catch {
            isSaving = false
            errorMessage = ProjectError.fromEvaluating(error).errorDescription
        }
    }
}
