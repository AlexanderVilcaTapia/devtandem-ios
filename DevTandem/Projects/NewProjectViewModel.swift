//
//  NewProjectViewModel.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 24/11/26.
//

import Foundation
import Observation

/// Formulario para que el cliente publique un proyecto con sus hitos.
/// Valida con `ProjectValidator` y guarda con `ProjectRepository`.
@MainActor
/// `Identifiable` (por identidad del objeto) para presentarlo con `sheet(item:)`.
@Observable
final class NewProjectViewModel: Identifiable {

    var form = ProjectForm()
    /// Mensaje de error de cada campo inválido (el primero de ese campo).
    private(set) var fieldErrors: [ProjectFormField: String] = [:]
    /// Error general (validación o guardado) que se muestra arriba del formulario.
    private(set) var errorMessage: String?
    private(set) var isSaving = false
    /// Primer campo con error, para mover el foco ahí.
    private(set) var firstInvalidField: ProjectFormField?

    @ObservationIgnored private let repository: ProjectRepository
    @ObservationIgnored private let accountService: AccountService
    @ObservationIgnored private let clientName: String
    @ObservationIgnored private let company: String
    @ObservationIgnored private let onCreated: (String) -> Void

    init(
        repository: ProjectRepository,
        accountService: AccountService,
        clientName: String,
        company: String,
        onCreated: @escaping (String) -> Void
    ) {
        self.repository = repository
        self.accountService = accountService
        self.clientName = clientName
        self.company = company
        self.onCreated = onCreated
    }

    var totalText: String {
        Money.soles(form.partialTotal)
    }

    func error(for field: ProjectFormField) -> String? {
        fieldErrors[field]
    }

    // MARK: - Hitos

    func addMilestone() {
        guard form.canAddMilestone, !isSaving else { return }
        form.milestones.append(MilestoneForm())
    }

    func removeMilestone(id: UUID) {
        guard form.canRemoveMilestone, !isSaving else { return }
        form.milestones.removeAll { $0.id == id }
        // Los errores de hitos se guardan por posición: al quitar uno, dejarían de apuntar bien.
        fieldErrors = fieldErrors.filter { field, _ in
            switch field {
            case .milestoneTitle, .milestoneDescription, .milestoneAmount, .milestones: return false
            default: return true
            }
        }
    }

    // MARK: - Guardar

    func save() async {
        guard !isSaving else { return }
        errorMessage = nil

        let project: ValidatedProject
        do throws(ProjectFormValidationError) {
            project = try ProjectValidator.validate(form)
        } catch {
            var messages: [ProjectFormField: String] = [:]
            for validationError in error.errors where messages[validationError.field] == nil {
                messages[validationError.field] = validationError.errorDescription
            }
            fieldErrors = messages
            firstInvalidField = error.errors.first?.field
            errorMessage = error.errors.count == 1
                ? error.errorDescription
                : "Revisa los \(error.errors.count) campos marcados."
            return
        }
        fieldErrors = [:]
        firstInvalidField = nil

        guard let uid = accountService.currentUserID else {
            errorMessage = ProjectError.sessionMissing.errorDescription
            return
        }

        isSaving = true
        // La fecha es provisional: el repositorio la reemplaza por la hora del servidor.
        let record = project.makeRecord(clientId: uid, clientName: clientName, company: company, createdAt: Date())
        do throws(RemoteDataError) {
            let projectId = try await repository.create(record)
            isSaving = false
            onCreated(projectId)
        } catch {
            isSaving = false
            errorMessage = ProjectError.from(error).errorDescription
        }
    }
}
