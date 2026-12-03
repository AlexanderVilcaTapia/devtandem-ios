//
//  Project.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 24/11/26.
//

import Foundation

/// Estado de un proyecto en `/projects/{id}/status`. El `rawValue` es el valor guardado.
/// Flujo del mercado: el cliente publica y recibe propuestas (`open`) → acepta la de un senior
/// (`evaluated`) → el senior elige a un junior entre los postulantes (`inProgress`).
nonisolated enum ProjectStatus: String, CaseIterable, Codable, Sendable {
    /// Publicado por el cliente; los seniors envían propuestas.
    case open
    /// El cliente aceptó una propuesta: hay senior asignado, stack, precio e hitos. Los juniors postulan.
    case evaluated
    /// El senior eligió a un junior y el trabajo empezó.
    case inProgress

    var title: String {
        switch self {
        case .open: return "Recibiendo propuestas"
        case .evaluated: return "Senior asignado"
        case .inProgress: return "En curso"
        }
    }

    /// true si el estado exige un senior asignado con su propuesta (stack, precio e hitos).
    var requiresMentor: Bool { self != .open }

    /// true si el estado exige un junior elegido.
    var requiresJunior: Bool { self == .inProgress }
}

/// Estado del pago en custodia (escrow) de un hito. Los pagos de DevTándem son simulados.
/// El `rawValue` es el valor guardado en `milestones/mN/escrowStatus`.
nonisolated enum EscrowStatus: String, CaseIterable, Codable, Sendable {
    /// El cliente depositó el monto; queda retenido hasta aprobar el hito.
    case funded
    /// El junior entregó y el mentor está revisando el código.
    case inReview
    /// El hito se aprobó y el pago se liberó al junior.
    case released

    var title: String {
        switch self {
        case .funded: return "En custodia"
        case .inReview: return "En revisión del mentor"
        case .released: return "Liberado"
        }
    }

    var symbolName: String {
        switch self {
        case .funded: return "lock.fill"
        case .inReview: return "magnifyingglass"
        case .released: return "checkmark.circle.fill"
        }
    }
}

/// Complejidad estimada de un hito. El `rawValue` es el valor guardado.
nonisolated enum MilestoneComplexity: String, CaseIterable, Codable, Sendable {
    case low
    case medium
    case high

    var title: String {
        switch self {
        case .low: return "Baja"
        case .medium: return "Media"
        case .high: return "Alta"
        }
    }
}

/// Hito tal como lo propone un senior: título, complejidad, días estimados y monto en soles enteros.
nonisolated struct MilestonePlan: Codable, Equatable, Sendable {
    let title: String
    let complexity: MilestoneComplexity
    let estimatedDays: Int
    let amount: Int
}

/// Hito de un proyecto con senior asignado: el de la propuesta aceptada más su pago en custodia.
nonisolated struct Milestone: Codable, Equatable, Sendable {
    let title: String
    let complexity: MilestoneComplexity
    let estimatedDays: Int
    let amount: Int
    let escrowStatus: EscrowStatus

    init(title: String, complexity: MilestoneComplexity, estimatedDays: Int, amount: Int, escrowStatus: EscrowStatus) {
        self.title = title
        self.complexity = complexity
        self.estimatedDays = estimatedDays
        self.amount = amount
        self.escrowStatus = escrowStatus
    }

    /// Hito de la propuesta aceptada, con el monto en custodia.
    init(plan: MilestonePlan, escrowStatus: EscrowStatus = .funded) {
        self.init(
            title: plan.title,
            complexity: plan.complexity,
            estimatedDays: plan.estimatedDays,
            amount: plan.amount,
            escrowStatus: escrowStatus
        )
    }

    var plan: MilestonePlan {
        MilestonePlan(title: title, complexity: complexity, estimatedDays: estimatedDays, amount: amount)
    }
}

/// Datos de un proyecto tal como se guardan en Realtime Database, en `/projects/{projectId}`.
/// El id no se guarda dentro: es la clave del nodo (ver `Project`).
///
/// JSON que produce (contrato de datos):
/// ```
/// siempre: clientId, clientName, company, title, description, referenceBudget, status, createdAt (ms)
/// desde evaluated: mentorId, mentorName, techStack { techId: true }, price,
///                  milestones { m1: { title, complexity, estimatedDays, amount, escrowStatus }, … m5 }
/// desde inProgress: juniorId, juniorName, takenAt (ms)
/// ```
/// La lectura es estricta: un registro con la forma anterior (hitos sin complejidad o sin
/// presupuesto de referencia) no se puede decodificar y la lista lo omite con un log.
nonisolated struct ProjectRecord: Codable, Equatable, Sendable {
    let clientId: String
    let clientName: String
    let company: String
    let title: String
    let description: String
    /// Presupuesto de referencia del cliente, en soles enteros. Orienta a los seniors; no es el precio.
    let referenceBudget: Int
    let status: ProjectStatus
    let createdAt: Date
    let mentorId: String?
    let mentorName: String?
    /// Ids del banco de tecnologías, en el orden del banco. Vacío mientras el proyecto está `open`.
    let techStack: [String]
    /// Precio de la propuesta aceptada (suma de los montos de los hitos). nil mientras está `open`.
    let price: Int?
    /// Hitos de la propuesta aceptada. Vacío mientras está `open`.
    let milestones: [Milestone]
    let juniorId: String?
    let juniorName: String?
    let takenAt: Date?

    /// Máximo de hitos por proyecto: tantas claves como `m1…m5` existen en las reglas.
    static let maximumMilestones = ContractCoding.maximumMilestones
    /// Máximo de tecnologías del stack. Las reglas cuentan las claves con el mismo límite.
    static let maximumTechStack = 8

    init(
        clientId: String,
        clientName: String,
        company: String,
        title: String,
        description: String,
        referenceBudget: Int,
        status: ProjectStatus,
        createdAt: Date,
        mentorId: String? = nil,
        mentorName: String? = nil,
        techStack: [String] = [],
        price: Int? = nil,
        milestones: [Milestone] = [],
        juniorId: String? = nil,
        juniorName: String? = nil,
        takenAt: Date? = nil
    ) {
        self.clientId = clientId
        self.clientName = clientName
        self.company = company
        self.title = title
        self.description = description
        self.referenceBudget = referenceBudget
        self.status = status
        self.createdAt = createdAt
        self.mentorId = mentorId
        self.mentorName = mentorName
        self.techStack = TechnologyBank.sortedIDs(techStack)
        self.price = price
        self.milestones = milestones
        self.juniorId = juniorId
        self.juniorName = juniorName
        self.takenAt = takenAt
    }

    // MARK: - Valores derivados

    /// Reparto 60/20/20 del precio. nil mientras no hay propuesta aceptada.
    var priceBreakdown: PriceBreakdown? {
        price.map(PriceBreakdown.init(total:))
    }

    /// Suma de los días estimados de los hitos.
    var totalDays: Int {
        milestones.reduce(0) { $0 + $1.estimatedDays }
    }

    var releasedCount: Int {
        milestones.filter { $0.escrowStatus == .released }.count
    }

    /// Fracción de hitos con el pago liberado (0 si no hay hitos).
    var progress: Double {
        milestones.isEmpty ? 0 : Double(releasedCount) / Double(milestones.count)
    }

    /// Tecnologías del stack que también están en la lista dada: ids, nombres o alias del banco
    /// (un perfil antiguo pudo guardar "Swift" en lugar de "swift"). Se devuelven en el orden del stack.
    func sharedTechnologies(with otherTechnologies: [String]) -> [Technology] {
        let known = Set(otherTechnologies.compactMap { TechnologyBank.resolve($0)?.id })
        return techStack.filter { known.contains($0) }.compactMap(TechnologyBank.technology(id:))
    }

    // MARK: - Codable

    enum CodingKeys: String, CodingKey {
        case clientId, clientName, company, title, description, referenceBudget, status, createdAt
        case mentorId, mentorName, techStack, price, milestones
        case juniorId, juniorName, takenAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        clientId = try container.decode(String.self, forKey: .clientId)
        clientName = try container.decode(String.self, forKey: .clientName)
        company = try container.decode(String.self, forKey: .company)
        title = try container.decode(String.self, forKey: .title)
        description = try container.decode(String.self, forKey: .description)
        referenceBudget = try container.decode(Int.self, forKey: .referenceBudget)
        status = try container.decode(ProjectStatus.self, forKey: .status)
        createdAt = try ContractCoding.decodeDate(in: container, forKey: .createdAt)
        mentorId = try container.decodeIfPresent(String.self, forKey: .mentorId)
        mentorName = try container.decodeIfPresent(String.self, forKey: .mentorName)
        price = try container.decodeIfPresent(Int.self, forKey: .price)
        juniorId = try container.decodeIfPresent(String.self, forKey: .juniorId)
        juniorName = try container.decodeIfPresent(String.self, forKey: .juniorName)
        takenAt = try container.decodeIfPresent(Double.self, forKey: .takenAt)
            .map { Date(timeIntervalSince1970: $0 / 1000) }

        techStack = container.contains(.techStack)
            ? try ContractCoding.decodeTechnologyIDs(in: container, forKey: .techStack, maximum: Self.maximumTechStack)
            : []
        milestones = container.contains(.milestones)
            ? try ContractCoding.decodeMilestones(Milestone.self, in: container, forKey: .milestones)
            : []

        // Cada estado exige los datos de quienes ya intervinieron, y nada más.
        let hasProposal = mentorId != nil && mentorName != nil && !techStack.isEmpty && price != nil && !milestones.isEmpty
        let hasAnyProposalData = mentorId != nil || mentorName != nil || !techStack.isEmpty || price != nil || !milestones.isEmpty
        if status.requiresMentor ? !hasProposal : hasAnyProposalData {
            throw DecodingError.dataCorruptedError(
                forKey: .status,
                in: container,
                debugDescription: "El estado \(status.rawValue) no coincide con los datos de la propuesta aceptada"
            )
        }
        let hasJunior = juniorId != nil && juniorName != nil && takenAt != nil
        let hasAnyJuniorData = juniorId != nil || juniorName != nil || takenAt != nil
        if status.requiresJunior ? !hasJunior : hasAnyJuniorData {
            throw DecodingError.dataCorruptedError(
                forKey: .status,
                in: container,
                debugDescription: "El estado \(status.rawValue) no coincide con los datos del junior"
            )
        }
        if let price, price != milestones.reduce(0, { $0 + $1.amount }) {
            throw DecodingError.dataCorruptedError(
                forKey: .price,
                in: container,
                debugDescription: "El precio debe ser la suma de los montos de los hitos"
            )
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(clientId, forKey: .clientId)
        try container.encode(clientName, forKey: .clientName)
        try container.encode(company, forKey: .company)
        try container.encode(title, forKey: .title)
        try container.encode(description, forKey: .description)
        try container.encode(referenceBudget, forKey: .referenceBudget)
        try container.encode(status, forKey: .status)
        try container.encode(UserProfile.milliseconds(from: createdAt), forKey: .createdAt)
        try container.encodeIfPresent(mentorId, forKey: .mentorId)
        try container.encodeIfPresent(mentorName, forKey: .mentorName)
        try container.encodeIfPresent(price, forKey: .price)
        try container.encodeIfPresent(juniorId, forKey: .juniorId)
        try container.encodeIfPresent(juniorName, forKey: .juniorName)
        try container.encodeIfPresent(takenAt.map(UserProfile.milliseconds(from:)), forKey: .takenAt)

        guard techStack.count <= Self.maximumTechStack else {
            throw EncodingError.invalidValue(
                techStack,
                EncodingError.Context(
                    codingPath: encoder.codingPath + [CodingKeys.techStack],
                    debugDescription: "El stack tiene como máximo \(Self.maximumTechStack) tecnologías"
                )
            )
        }
        if !techStack.isEmpty {
            try container.encode(ContractCoding.technologyMap(techStack), forKey: .techStack)
        }
        if !milestones.isEmpty {
            try ContractCoding.encodeMilestones(milestones, in: &container, forKey: .milestones)
        }
    }
}

/// Proyecto con su id (la clave del nodo en `/projects`). Expone los campos de `ProjectRecord`
/// directamente: `project.title` equivale a `project.record.title`.
@dynamicMemberLookup
nonisolated struct Project: Identifiable, Equatable, Sendable {
    let id: String
    let record: ProjectRecord

    subscript<Value>(dynamicMember keyPath: KeyPath<ProjectRecord, Value>) -> Value {
        record[keyPath: keyPath]
    }
}
