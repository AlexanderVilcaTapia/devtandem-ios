//
//  ProjectForm.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 24/11/26.
//

import Foundation

/// Límites de proyectos, propuestas y postulaciones. Las reglas de Realtime Database usan los mismos
/// (DatabaseRulesTests lo comprueba).
nonisolated enum ProjectLimits {
    static let maximumTitleLength = 80
    static let maximumDescriptionLength = 1000
    /// Presupuesto de referencia del cliente, en soles enteros.
    static let minimumReferenceBudget = 50
    static let maximumReferenceBudget = 100_000
    /// Máximo de tecnologías del stack que propone el senior.
    static let maximumTechnologies = ProjectRecord.maximumTechStack
    static let maximumMilestones = ProjectRecord.maximumMilestones
    static let maximumMilestoneTitleLength = 80
    /// Monto de un hito, en soles enteros.
    static let minimumAmount = 50
    static let maximumAmount = 20_000
    /// Días estimados de un hito.
    static let minimumEstimatedDays = 1
    static let maximumEstimatedDays = 365
    /// Mensaje de la propuesta del senior (obligatorio).
    static let maximumProposalMessageLength = 1000
    /// Mensaje de la postulación del junior (opcional).
    static let maximumApplicationMessageLength = 500
}

/// Lo que el cliente escribe en el formulario de un proyecto nuevo, sin validar.
nonisolated struct ProjectForm: Equatable {
    var title = ""
    var description = ""
    /// Presupuesto de referencia como texto, tal como lo escribe el usuario.
    var referenceBudget = ""
}

/// Proyecto ya validado y normalizado, listo para guardar.
nonisolated struct ValidatedProject: Equatable {
    let title: String
    let description: String
    let referenceBudget: Int

    /// Registro a guardar en `/projects/{id}`: abierto, sin senior, sin stack, sin precio, sin hitos y sin junior.
    /// `createdAt` lo reemplaza el repositorio por la hora del servidor.
    func makeRecord(clientId: String, clientName: String, company: String, createdAt: Date) -> ProjectRecord {
        ProjectRecord(
            clientId: clientId,
            clientName: clientName,
            company: company,
            title: title,
            description: description,
            referenceBudget: referenceBudget,
            status: .open,
            createdAt: createdAt
        )
    }
}
