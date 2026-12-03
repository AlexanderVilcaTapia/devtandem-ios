//
//  ProposalValidator.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 2/12/26.
//

import Foundation

/// Valida la propuesta de un senior con las piezas de `ProjectValidator`: stack, mensaje y de 1 a 5 hitos.
/// Revisa todos los campos y lanza `ProjectFormValidationError` con todos los errores, en el orden del formulario.
nonisolated enum ProposalValidator {

    static func validate(_ form: ProposalForm) throws(ProjectFormValidationError) -> ValidatedProposal {
        var errors: [ProjectValidationError] = []

        var techStack: [String] = []
        do throws(ProjectValidationError) {
            techStack = try ProjectValidator.validateTechStack(form.techStack)
        } catch {
            errors.append(error)
        }

        let message = ProjectValidator.validateMessage(
            form.message,
            required: true,
            maximum: ProjectLimits.maximumProposalMessageLength,
            errors: &errors
        )

        if form.milestones.isEmpty {
            errors.append(.noMilestones)
        } else if form.milestones.count > ProjectLimits.maximumMilestones {
            errors.append(.tooManyMilestones(maximum: ProjectLimits.maximumMilestones))
        }

        var milestones: [MilestonePlan] = []
        for (index, milestone) in form.milestones.prefix(ProjectLimits.maximumMilestones).enumerated() {
            if let valid = ProjectValidator.validateMilestone(milestone, index: index, errors: &errors) {
                milestones.append(valid)
            }
        }

        guard errors.isEmpty, let message else {
            throw ProjectFormValidationError(errors: errors)
        }
        return ValidatedProposal(techStack: techStack, message: message, milestones: milestones)
    }
}
