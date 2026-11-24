//
//  ProjectForm.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 24/11/26.
//

import Foundation

/// Límites de un proyecto. Las reglas de Realtime Database usan los mismos (DatabaseRulesTests lo comprueba).
nonisolated enum ProjectLimits {
    static let maximumTitleLength = 80
    static let maximumDescriptionLength = 1000
    static let maximumTechnologies = 10
    static let maximumMilestones = ProjectRecord.maximumMilestones
    static let maximumMilestoneTitleLength = 80
    static let maximumMilestoneDescriptionLength = 500
    /// Monto de un hito, en soles enteros.
    static let minimumAmount = 50
    static let maximumAmount = 20_000
}

/// Lo que el cliente escribe en el formulario de un hito, sin validar.
nonisolated struct MilestoneForm: Identifiable, Equatable {
    /// Solo identifica la fila en la UI; no se guarda.
    let id: UUID
    var title: String
    var description: String
    /// Monto como texto, tal como lo escribe el usuario.
    var amount: String

    init(id: UUID = UUID(), title: String = "", description: String = "", amount: String = "") {
        self.id = id
        self.title = title
        self.description = description
        self.amount = amount
    }
}

/// Lo que el cliente escribe en el formulario de un proyecto nuevo, sin validar.
nonisolated struct ProjectForm: Equatable {
    var title = ""
    var description = ""
    /// Tecnologías separadas por comas.
    var technologies = ""
    var milestones: [MilestoneForm] = [MilestoneForm()]

    var canAddMilestone: Bool {
        milestones.count < ProjectLimits.maximumMilestones
    }

    var canRemoveMilestone: Bool {
        milestones.count > 1
    }

    /// Suma de los montos que ya son válidos (dentro del rango permitido), para mostrar el total
    /// mientras se escribe. Ignorar los que están fuera de rango evita desbordar `Int` con números enormes.
    var partialTotal: Int {
        let range = ProjectLimits.minimumAmount...ProjectLimits.maximumAmount
        return milestones
            .compactMap { ProjectValidator.parsedAmount($0.amount) }
            .filter { range.contains($0) }
            .reduce(0, +)
    }
}

/// Proyecto ya validado y normalizado, listo para guardar.
nonisolated struct ValidatedProject: Equatable {
    struct ValidatedMilestone: Equatable {
        let title: String
        let description: String
        let amount: Int
    }

    let title: String
    let description: String
    let technologies: [String]
    let milestones: [ValidatedMilestone]

    var totalAmount: Int {
        milestones.reduce(0) { $0 + $1.amount }
    }

    /// Registro a guardar en `/projects/{id}`: abierto, sin junior y con cada hito en custodia.
    /// `createdAt` lo reemplaza el repositorio por la hora del servidor.
    func makeRecord(clientId: String, clientName: String, company: String, createdAt: Date) -> ProjectRecord {
        ProjectRecord(
            clientId: clientId,
            clientName: clientName,
            company: company,
            title: title,
            description: description,
            technologies: technologies,
            status: .open,
            createdAt: createdAt,
            milestones: milestones.map {
                Milestone(title: $0.title, description: $0.description, amount: $0.amount, status: .funded)
            }
        )
    }
}
