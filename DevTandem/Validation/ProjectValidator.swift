//
//  ProjectValidator.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 24/11/26.
//

import Foundation

/// Campo del formulario de proyecto que hay que marcar en la UI.
/// Los campos de un hito llevan su posición (0 para el primero).
nonisolated enum ProjectFormField: Hashable {
    case title
    case description
    case milestones
    /// Stack de tecnologías que define el mentor al evaluar.
    case techStack
    case milestoneTitle(Int)
    case milestoneDescription(Int)
    case milestoneAmount(Int)
}

/// Un error de validación del formulario de proyecto, con su mensaje en español.
nonisolated enum ProjectValidationError: LocalizedError, Equatable {
    case emptyTitle
    case titleTooLong(maximum: Int)
    case emptyDescription
    case descriptionTooLong(maximum: Int)
    case noMilestones
    case tooManyMilestones(maximum: Int)
    case emptyMilestoneTitle(index: Int)
    case milestoneTitleTooLong(index: Int, maximum: Int)
    case milestoneDescriptionTooLong(index: Int, maximum: Int)
    case emptyAmount(index: Int)
    case invalidAmount(index: Int)
    case amountOutOfRange(index: Int, minimum: Int, maximum: Int)
    case emptyTechStack
    case missingIOSTechnology
    case tooManyTechnologies(maximum: Int)
    case unknownTechnology(id: String)

    var field: ProjectFormField {
        switch self {
        case .emptyTitle, .titleTooLong:
            return .title
        case .emptyDescription, .descriptionTooLong:
            return .description
        case .noMilestones, .tooManyMilestones:
            return .milestones
        case .emptyMilestoneTitle(let index), .milestoneTitleTooLong(let index, _):
            return .milestoneTitle(index)
        case .milestoneDescriptionTooLong(let index, _):
            return .milestoneDescription(index)
        case .emptyAmount(let index), .invalidAmount(let index), .amountOutOfRange(let index, _, _):
            return .milestoneAmount(index)
        case .emptyTechStack, .missingIOSTechnology, .tooManyTechnologies, .unknownTechnology:
            return .techStack
        }
    }

    var errorDescription: String? {
        switch self {
        case .emptyTitle:
            return "Ingresa el título del proyecto."
        case .titleTooLong(let maximum):
            return "El título admite hasta \(maximum) caracteres."
        case .emptyDescription:
            return "Describe qué necesitas en el proyecto."
        case .descriptionTooLong(let maximum):
            return "La descripción admite hasta \(maximum) caracteres."
        case .noMilestones:
            return "Agrega al menos un hito."
        case .tooManyMilestones(let maximum):
            return "Un proyecto admite como máximo \(maximum) hitos."
        case .emptyMilestoneTitle(let index):
            return "Hito \(index + 1): ingresa el título."
        case .milestoneTitleTooLong(let index, let maximum):
            return "Hito \(index + 1): el título admite hasta \(maximum) caracteres."
        case .milestoneDescriptionTooLong(let index, let maximum):
            return "Hito \(index + 1): la descripción admite hasta \(maximum) caracteres."
        case .emptyAmount(let index):
            return "Hito \(index + 1): ingresa el monto en soles."
        case .invalidAmount(let index):
            return "Hito \(index + 1): ingresa el monto en soles enteros, solo con números (sin decimales)."
        case .amountOutOfRange(let index, let minimum, let maximum):
            return "Hito \(index + 1): el monto debe estar entre S/ \(minimum) y S/ \(maximum)."
        case .emptyTechStack:
            return "Elige al menos una tecnología para el proyecto."
        case .missingIOSTechnology:
            return "El proyecto debe incluir al menos una tecnología iOS (por ejemplo Swift o SwiftUI)."
        case .tooManyTechnologies(let maximum):
            return "Elige como máximo \(maximum) tecnologías."
        case .unknownTechnology:
            return "Hay una tecnología que no está en el banco de DevTándem."
        }
    }
}

/// Resultado fallido de validar el formulario: todos los errores, en el orden de los campos.
/// La UI muestra el mensaje del primero y marca todos los campos de `fields`.
nonisolated struct ProjectFormValidationError: LocalizedError, Equatable {
    /// Nunca está vacío: solo se lanza cuando hay al menos un error.
    let errors: [ProjectValidationError]

    var fields: Set<ProjectFormField> { Set(errors.map(\.field)) }

    var errorDescription: String? { errors.first?.errorDescription }
}

/// Valida el formulario de un proyecto nuevo. Revisa todos los campos y lanza
/// `ProjectFormValidationError` con todos los errores.
nonisolated enum ProjectValidator {

    static func validate(_ form: ProjectForm) throws(ProjectFormValidationError) -> ValidatedProject {
        var errors: [ProjectValidationError] = []

        let title = trimmed(form.title)
        if title.isEmpty {
            errors.append(.emptyTitle)
        } else if FieldValidators.textLength(title) > ProjectLimits.maximumTitleLength {
            errors.append(.titleTooLong(maximum: ProjectLimits.maximumTitleLength))
        }

        let description = trimmed(form.description)
        if description.isEmpty {
            errors.append(.emptyDescription)
        } else if FieldValidators.textLength(description) > ProjectLimits.maximumDescriptionLength {
            errors.append(.descriptionTooLong(maximum: ProjectLimits.maximumDescriptionLength))
        }

        if form.milestones.isEmpty {
            errors.append(.noMilestones)
        } else if form.milestones.count > ProjectLimits.maximumMilestones {
            errors.append(.tooManyMilestones(maximum: ProjectLimits.maximumMilestones))
        }

        var milestones: [ValidatedProject.ValidatedMilestone] = []
        for (index, milestone) in form.milestones.prefix(ProjectLimits.maximumMilestones).enumerated() {
            if let valid = validateMilestone(milestone, index: index, errors: &errors) {
                milestones.append(valid)
            }
        }

        guard errors.isEmpty else {
            throw ProjectFormValidationError(errors: errors)
        }
        return ValidatedProject(
            title: title,
            description: description,
            milestones: milestones
        )
    }

    /// Stack que define el mentor: ids del banco, sin repetir, entre 1 y 8, con al menos una tecnología iOS.
    /// Devuelve los ids en el orden del banco, listos para `ProjectRepository.evaluate`.
    static func validateTechStack(_ ids: [String]) throws(ProjectValidationError) -> [String] {
        var unique: [String] = []
        for id in ids where !unique.contains(id) {
            guard TechnologyBank.technology(id: id) != nil else { throw .unknownTechnology(id: id) }
            unique.append(id)
        }
        guard !unique.isEmpty else { throw .emptyTechStack }
        guard unique.count <= ProjectLimits.maximumTechnologies else {
            throw .tooManyTechnologies(maximum: ProjectLimits.maximumTechnologies)
        }
        guard unique.contains(where: { TechnologyBank.iosIDs.contains($0) }) else { throw .missingIOSTechnology }
        return TechnologyBank.sortedIDs(unique)
    }

    /// Monto en soles enteros: acepta espacios y un prefijo "S/" opcional; solo dígitos.
    /// Devuelve nil si no es un número entero válido.
    static func parsedAmount(_ raw: String) -> Int? {
        var text = trimmed(raw)
        if text.uppercased().hasPrefix("S/") {
            text = trimmed(String(text.dropFirst(2)))
        }
        guard !text.isEmpty, text.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        return Int(text)
    }

    // MARK: - Hitos

    private static func validateMilestone(
        _ milestone: MilestoneForm,
        index: Int,
        errors: inout [ProjectValidationError]
    ) -> ValidatedProject.ValidatedMilestone? {
        let errorCountBefore = errors.count

        let title = trimmed(milestone.title)
        if title.isEmpty {
            errors.append(.emptyMilestoneTitle(index: index))
        } else if FieldValidators.textLength(title) > ProjectLimits.maximumMilestoneTitleLength {
            errors.append(.milestoneTitleTooLong(index: index, maximum: ProjectLimits.maximumMilestoneTitleLength))
        }

        let description = trimmed(milestone.description)
        if FieldValidators.textLength(description) > ProjectLimits.maximumMilestoneDescriptionLength {
            errors.append(.milestoneDescriptionTooLong(
                index: index,
                maximum: ProjectLimits.maximumMilestoneDescriptionLength
            ))
        }

        var amount = 0
        if trimmed(milestone.amount).isEmpty {
            errors.append(.emptyAmount(index: index))
        } else if let parsed = parsedAmount(milestone.amount) {
            if (ProjectLimits.minimumAmount...ProjectLimits.maximumAmount).contains(parsed) {
                amount = parsed
            } else {
                errors.append(.amountOutOfRange(
                    index: index,
                    minimum: ProjectLimits.minimumAmount,
                    maximum: ProjectLimits.maximumAmount
                ))
            }
        } else {
            errors.append(.invalidAmount(index: index))
        }

        guard errors.count == errorCountBefore else { return nil }
        return ValidatedProject.ValidatedMilestone(title: title, description: description, amount: amount)
    }

    private static func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
