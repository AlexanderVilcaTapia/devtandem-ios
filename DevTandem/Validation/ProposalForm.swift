//
//  ProposalForm.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 2/12/26.
//

import Foundation

/// Lo que el senior escribe para un hito de su propuesta, sin validar.
nonisolated struct MilestonePlanForm: Identifiable, Equatable {
    /// Solo identifica la fila en la UI; no se guarda.
    let id: UUID
    var title: String
    var complexity: MilestoneComplexity
    /// Días y monto como texto, tal como los escribe el usuario.
    var estimatedDays: String
    var amount: String

    init(
        id: UUID = UUID(),
        title: String = "",
        complexity: MilestoneComplexity = .medium,
        estimatedDays: String = "",
        amount: String = ""
    ) {
        self.id = id
        self.title = title
        self.complexity = complexity
        self.estimatedDays = estimatedDays
        self.amount = amount
    }

    /// Fila para editar un hito ya enviado.
    init(plan: MilestonePlan) {
        self.init(
            title: plan.title,
            complexity: plan.complexity,
            estimatedDays: "\(plan.estimatedDays)",
            amount: "\(plan.amount)"
        )
    }
}

/// Lo que el senior escribe en su propuesta, sin validar.
nonisolated struct ProposalForm: Equatable {
    /// Ids del banco elegidos con `TechnologyPicker`.
    var techStack: [String] = []
    var message = ""
    var milestones: [MilestonePlanForm] = [MilestonePlanForm()]

    init() {}

    /// Formulario con los datos de una propuesta ya enviada, para editarla.
    init(proposal: ProposalRecord) {
        techStack = proposal.techStack
        message = proposal.message
        milestones = proposal.milestones.map(MilestonePlanForm.init(plan:))
    }

    var canAddMilestone: Bool {
        milestones.count < ProjectLimits.maximumMilestones
    }

    var canRemoveMilestone: Bool {
        milestones.count > 1
    }

    /// Suma de los montos que ya son válidos (dentro del rango permitido), para mostrar el precio
    /// y su reparto mientras se escribe. Ignorar los que están fuera de rango evita desbordar `Int`.
    var partialTotal: Int {
        let range = ProjectLimits.minimumAmount...ProjectLimits.maximumAmount
        return milestones
            .compactMap { ProjectValidator.parsedAmount($0.amount) }
            .filter { range.contains($0) }
            .reduce(0, +)
    }

    /// Suma de los días que ya son válidos, con el mismo criterio que `partialTotal`.
    var partialDays: Int {
        let range = ProjectLimits.minimumEstimatedDays...ProjectLimits.maximumEstimatedDays
        return milestones
            .compactMap { ProjectValidator.parsedNumber($0.estimatedDays) }
            .filter { range.contains($0) }
            .reduce(0, +)
    }
}

/// Propuesta ya validada y normalizada, lista para guardar.
nonisolated struct ValidatedProposal: Equatable {
    let techStack: [String]
    let message: String
    let milestones: [MilestonePlan]

    var price: Int {
        milestones.reduce(0) { $0 + $1.amount }
    }

    var totalDays: Int {
        milestones.reduce(0) { $0 + $1.estimatedDays }
    }

    /// Registro a guardar en `/proposals/{projectId}/{mentorId}`. Las fechas las reemplaza el repositorio:
    /// `updatedAt` siempre por la hora del servidor y `createdAt` solo al enviarla por primera vez.
    func makeRecord(mentorName: String, createdAt: Date, updatedAt: Date) -> ProposalRecord {
        ProposalRecord(
            mentorName: mentorName,
            message: message,
            techStack: techStack,
            milestones: milestones,
            createdAt: createdAt,
            updatedAt: updatedAt
        )
    }
}
