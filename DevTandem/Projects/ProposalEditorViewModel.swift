//
//  ProposalEditorViewModel.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 2/12/26.
//

import Foundation
import Observation

/// Formulario de la propuesta del senior (nueva o para editar): stack, mensaje y de 1 a 5 hitos,
/// con el precio y su reparto en vivo. Valida con `ProposalValidator` y guarda con `ProjectRepository`.
/// `Identifiable` (por identidad del objeto) para presentarlo con `sheet(item:)`.
@MainActor
@Observable
final class ProposalEditorViewModel: Identifiable {

    var form: ProposalForm
    /// Mensaje de error de cada campo inválido (el primero de ese campo).
    private(set) var fieldErrors: [ProjectFormField: String] = [:]
    /// Error general (validación o guardado) que se muestra arriba del formulario.
    private(set) var errorMessage: String?
    private(set) var isSaving = false
    /// Primer campo con error, para mover el foco ahí.
    private(set) var firstInvalidField: ProjectFormField?

    /// Proyecto en vivo (el mismo listener del detalle): si deja de estar abierto, el formulario se bloquea.
    let liveProject: LiveProjectViewModel
    /// Propuesta que se edita (nil si es nueva).
    let existing: Proposal?

    @ObservationIgnored private let repository: ProjectRepository
    @ObservationIgnored private let accountService: AccountService
    @ObservationIgnored private let mentorName: String
    @ObservationIgnored private let onSaved: () -> Void

    init(
        liveProject: LiveProjectViewModel,
        existing: Proposal?,
        repository: ProjectRepository,
        accountService: AccountService,
        mentorName: String,
        onSaved: @escaping () -> Void
    ) {
        self.liveProject = liveProject
        self.existing = existing
        self.repository = repository
        self.accountService = accountService
        self.mentorName = mentorName
        self.onSaved = onSaved
        form = existing.map { ProposalForm(proposal: $0.record) } ?? ProposalForm()
    }

    var isEditing: Bool { existing != nil }

    var project: Project { liveProject.project }

    /// true si ya no se puede enviar: el proyecto dejó de estar abierto o su estado no está confirmado.
    var isLocked: Bool { !liveProject.canChangeProposal }

    /// Motivo del bloqueo para mostrar arriba del formulario.
    var lockReason: String? { liveProject.proposalLockReason }

    /// Reparto en vivo de los montos ya válidos.
    var breakdown: PriceBreakdown {
        PriceBreakdown(total: form.partialTotal)
    }

    func error(for field: ProjectFormField) -> String? {
        fieldErrors[field]
    }

    // MARK: - Hitos

    func addMilestone() {
        guard form.canAddMilestone, !isSaving else { return }
        form.milestones.append(MilestonePlanForm())
    }

    func removeMilestone(id: UUID) {
        guard form.canRemoveMilestone, !isSaving else { return }
        form.milestones.removeAll { $0.id == id }
        // Los errores de hitos se guardan por posición: al quitar uno, dejarían de apuntar bien.
        fieldErrors = fieldErrors.filter { field, _ in
            switch field {
            case .milestoneTitle, .milestoneDays, .milestoneAmount, .milestones: return false
            default: return true
            }
        }
    }

    // MARK: - Guardar

    func save() async {
        guard !isSaving else { return }
        errorMessage = nil
        guard !isLocked else {
            errorMessage = lockReason
            return
        }

        let proposal: ValidatedProposal
        do throws(ProjectFormValidationError) {
            proposal = try ProposalValidator.validate(form)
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
        // Fechas provisionales: el repositorio pone la hora del servidor (y conserva createdAt al editar).
        let record = proposal.makeRecord(
            mentorName: mentorName,
            createdAt: existing?.createdAt ?? Date(),
            updatedAt: Date()
        )
        do throws(RemoteDataError) {
            try await repository.submitProposal(record, projectId: project.id, mentorId: uid, isNew: existing == nil)
            isSaving = false
            onSaved()
        } catch {
            isSaving = false
            errorMessage = ProjectError.fromProposalWrite(error, isAccepted: project.mentorId == uid).errorDescription
        }
    }
}
