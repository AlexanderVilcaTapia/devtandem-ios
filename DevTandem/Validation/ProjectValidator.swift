//
//  ProjectValidator.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 24/11/26.
//

import Foundation

/// Campo de los formularios de proyecto y de propuesta que hay que marcar en la UI.
/// Los campos de un hito llevan su posición (0 para el primero).
nonisolated enum ProjectFormField: Hashable {
    case title
    case description
    case referenceBudget
    /// Stack de tecnologías de la propuesta del senior.
    case techStack
    /// Mensaje de la propuesta o de la postulación.
    case message
    case milestones
    case milestoneTitle(Int)
    case milestoneDays(Int)
    case milestoneAmount(Int)
}

/// Un error de validación de un proyecto, una propuesta o una postulación, con su mensaje en español.
nonisolated enum ProjectValidationError: LocalizedError, Equatable {
    case emptyTitle
    case titleTooLong(maximum: Int)
    case emptyDescription
    case descriptionTooLong(maximum: Int)
    case emptyReferenceBudget
    case invalidReferenceBudget
    case referenceBudgetOutOfRange(minimum: Int, maximum: Int)
    case noMilestones
    case tooManyMilestones(maximum: Int)
    case emptyMilestoneTitle(index: Int)
    case milestoneTitleTooLong(index: Int, maximum: Int)
    case emptyDays(index: Int)
    case invalidDays(index: Int)
    case daysOutOfRange(index: Int, minimum: Int, maximum: Int)
    case emptyAmount(index: Int)
    case invalidAmount(index: Int)
    case amountOutOfRange(index: Int, minimum: Int, maximum: Int)
    case emptyTechStack
    case missingIOSTechnology
    case tooManyTechnologies(maximum: Int)
    case unknownTechnology(id: String)
    case emptyMessage
    case messageTooLong(maximum: Int)

    var field: ProjectFormField {
        switch self {
        case .emptyTitle, .titleTooLong:
            return .title
        case .emptyDescription, .descriptionTooLong:
            return .description
        case .emptyReferenceBudget, .invalidReferenceBudget, .referenceBudgetOutOfRange:
            return .referenceBudget
        case .noMilestones, .tooManyMilestones:
            return .milestones
        case .emptyMilestoneTitle(let index), .milestoneTitleTooLong(let index, _):
            return .milestoneTitle(index)
        case .emptyDays(let index), .invalidDays(let index), .daysOutOfRange(let index, _, _):
            return .milestoneDays(index)
        case .emptyAmount(let index), .invalidAmount(let index), .amountOutOfRange(let index, _, _):
            return .milestoneAmount(index)
        case .emptyTechStack, .missingIOSTechnology, .tooManyTechnologies, .unknownTechnology:
            return .techStack
        case .emptyMessage, .messageTooLong:
            return .message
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
        case .emptyReferenceBudget:
            return "Ingresa un presupuesto de referencia en soles."
        case .invalidReferenceBudget:
            return "Ingresa el presupuesto en soles enteros, solo con números (sin decimales)."
        case .referenceBudgetOutOfRange(let minimum, let maximum):
            return "El presupuesto de referencia debe estar entre S/ \(minimum) y S/ \(maximum)."
        case .noMilestones:
            return "Agrega al menos un hito."
        case .tooManyMilestones(let maximum):
            return "Una propuesta admite como máximo \(maximum) hitos."
        case .emptyMilestoneTitle(let index):
            return "Hito \(index + 1): ingresa el título."
        case .milestoneTitleTooLong(let index, let maximum):
            return "Hito \(index + 1): el título admite hasta \(maximum) caracteres."
        case .emptyDays(let index):
            return "Hito \(index + 1): ingresa los días estimados."
        case .invalidDays(let index):
            return "Hito \(index + 1): ingresa los días como un número entero."
        case .daysOutOfRange(let index, let minimum, let maximum):
            return "Hito \(index + 1): los días deben estar entre \(minimum) y \(maximum)."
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
        case .emptyMessage:
            return "Escribe un mensaje para el cliente."
        case .messageTooLong(let maximum):
            return "El mensaje admite hasta \(maximum) caracteres."
        }
    }
}

/// Resultado fallido de validar un formulario: todos los errores, en el orden de los campos.
/// La UI muestra el mensaje del primero y marca todos los campos de `fields`.
nonisolated struct ProjectFormValidationError: LocalizedError, Equatable {
    /// Nunca está vacío: solo se lanza cuando hay al menos un error.
    let errors: [ProjectValidationError]

    var fields: Set<ProjectFormField> { Set(errors.map(\.field)) }

    var errorDescription: String? { errors.first?.errorDescription }
}

/// Valida el formulario de un proyecto nuevo y ofrece las piezas que reutiliza `ProposalValidator`
/// (stack, hitos y números enteros).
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

        var referenceBudget = 0
        if trimmed(form.referenceBudget).isEmpty {
            errors.append(.emptyReferenceBudget)
        } else if let parsed = parsedAmount(form.referenceBudget) {
            let range = ProjectLimits.minimumReferenceBudget...ProjectLimits.maximumReferenceBudget
            if range.contains(parsed) {
                referenceBudget = parsed
            } else {
                errors.append(.referenceBudgetOutOfRange(
                    minimum: ProjectLimits.minimumReferenceBudget,
                    maximum: ProjectLimits.maximumReferenceBudget
                ))
            }
        } else {
            errors.append(.invalidReferenceBudget)
        }

        guard errors.isEmpty else {
            throw ProjectFormValidationError(errors: errors)
        }
        return ValidatedProject(title: title, description: description, referenceBudget: referenceBudget)
    }

    /// Stack de la propuesta: ids del banco, sin repetir, entre 1 y 8, con al menos una tecnología iOS.
    /// Devuelve los ids en el orden del banco.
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

    /// Mensaje recortado: obligatorio o no, con un largo máximo. Agrega el error y devuelve nil si no es válido.
    static func validateMessage(
        _ raw: String,
        required: Bool,
        maximum: Int,
        errors: inout [ProjectValidationError]
    ) -> String? {
        let message = trimmed(raw)
        if required && message.isEmpty {
            errors.append(.emptyMessage)
            return nil
        }
        if FieldValidators.textLength(message) > maximum {
            errors.append(.messageTooLong(maximum: maximum))
            return nil
        }
        return message
    }

    /// Monto en soles enteros: acepta espacios y un prefijo "S/" opcional; solo dígitos.
    /// Devuelve nil si no es un número entero válido.
    static func parsedAmount(_ raw: String) -> Int? {
        var text = trimmed(raw)
        if text.uppercased().hasPrefix("S/") {
            text = String(text.dropFirst(2))
        }
        return parsedNumber(text)
    }

    /// Número entero no negativo: acepta espacios alrededor; solo dígitos ASCII.
    static func parsedNumber(_ raw: String) -> Int? {
        let text = trimmed(raw)
        guard !text.isEmpty, text.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        return Int(text)
    }

    // MARK: - Hitos

    /// Valida un hito de una propuesta. Agrega sus errores (con su posición) y devuelve nil si hay alguno.
    static func validateMilestone(
        _ milestone: MilestonePlanForm,
        index: Int,
        errors: inout [ProjectValidationError]
    ) -> MilestonePlan? {
        let errorCountBefore = errors.count

        let title = trimmed(milestone.title)
        if title.isEmpty {
            errors.append(.emptyMilestoneTitle(index: index))
        } else if FieldValidators.textLength(title) > ProjectLimits.maximumMilestoneTitleLength {
            errors.append(.milestoneTitleTooLong(index: index, maximum: ProjectLimits.maximumMilestoneTitleLength))
        }

        var days = 0
        if trimmed(milestone.estimatedDays).isEmpty {
            errors.append(.emptyDays(index: index))
        } else if let parsed = parsedNumber(milestone.estimatedDays) {
            if (ProjectLimits.minimumEstimatedDays...ProjectLimits.maximumEstimatedDays).contains(parsed) {
                days = parsed
            } else {
                errors.append(.daysOutOfRange(
                    index: index,
                    minimum: ProjectLimits.minimumEstimatedDays,
                    maximum: ProjectLimits.maximumEstimatedDays
                ))
            }
        } else {
            errors.append(.invalidDays(index: index))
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
        return MilestonePlan(title: title, complexity: milestone.complexity, estimatedDays: days, amount: amount)
    }

    static func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
