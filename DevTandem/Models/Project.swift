//
//  Project.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 24/11/26.
//

import Foundation

/// Estado de un proyecto en `/projects/{id}/status`. El `rawValue` es el valor guardado.
nonisolated enum ProjectStatus: String, CaseIterable, Codable, Sendable {
    /// Publicado por el cliente, esperando que un junior lo tome.
    case open
    /// Un junior lo tomó y está trabajando en los hitos.
    case inProgress
    /// Todos los hitos se liberaron. Lo escribe la Sección 4 (revisión del mentor).
    case completed

    var title: String {
        switch self {
        case .open: return "Esperando junior"
        case .inProgress: return "En curso"
        case .completed: return "Terminado"
        }
    }
}

/// Estado del pago en custodia (escrow) de un hito. Los pagos de DevTándem son simulados.
/// El `rawValue` es el valor guardado en `milestones/mN/status`.
nonisolated enum EscrowStatus: String, CaseIterable, Codable, Sendable {
    /// El cliente depositó el monto; queda retenido hasta aprobar el hito.
    case funded
    /// El junior entregó y el mentor está revisando el código. Lo escribe la Sección 4.
    case inReview
    /// El hito se aprobó y el pago se liberó al junior. Lo escribe la Sección 4.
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

/// Hito de un proyecto. El monto está en soles enteros.
nonisolated struct Milestone: Codable, Equatable, Sendable {
    let title: String
    let description: String
    let amount: Int
    let status: EscrowStatus
}

/// Datos de un proyecto tal como se guardan en Realtime Database, en `/projects/{projectId}`.
/// El id no se guarda dentro: es la clave del nodo (ver `Project`).
///
/// JSON que produce (contrato de datos):
/// ```
/// clientId, clientName, company, title, description, technologies[], status,
/// createdAt (milisegundos), juniorId?, juniorName?, takenAt? (milisegundos),
/// milestones: { m1: { title, description, amount, status }, m2: …, … m5 }
/// ```
/// Los hitos se guardan con claves fijas `m1…m5` (no como array) para que las reglas de seguridad
/// puedan validar cada uno, la cantidad máxima y que no haya huecos.
nonisolated struct ProjectRecord: Codable, Equatable, Sendable {
    let clientId: String
    let clientName: String
    let company: String
    let title: String
    let description: String
    let technologies: [String]
    let status: ProjectStatus
    let createdAt: Date
    let juniorId: String?
    let juniorName: String?
    let takenAt: Date?
    let milestones: [Milestone]

    /// Máximo de hitos por proyecto: tantas claves como `m1…m5` existen en las reglas.
    static let maximumMilestones = 5

    init(
        clientId: String,
        clientName: String,
        company: String,
        title: String,
        description: String,
        technologies: [String],
        status: ProjectStatus,
        createdAt: Date,
        juniorId: String? = nil,
        juniorName: String? = nil,
        takenAt: Date? = nil,
        milestones: [Milestone]
    ) {
        self.clientId = clientId
        self.clientName = clientName
        self.company = company
        self.title = title
        self.description = description
        self.technologies = technologies
        self.status = status
        self.createdAt = createdAt
        self.juniorId = juniorId
        self.juniorName = juniorName
        self.takenAt = takenAt
        self.milestones = milestones
    }

    // MARK: - Valores derivados

    /// Suma de los montos de todos los hitos, en soles.
    var totalAmount: Int {
        milestones.reduce(0) { $0 + $1.amount }
    }

    var releasedCount: Int {
        milestones.filter { $0.status == .released }.count
    }

    /// Fracción de hitos con el pago liberado (0 si no hay hitos).
    var progress: Double {
        milestones.isEmpty ? 0 : Double(releasedCount) / Double(milestones.count)
    }

    /// Tecnologías del proyecto que también están en la lista dada, sin distinguir mayúsculas.
    func sharedTechnologies(with otherTechnologies: [String]) -> [String] {
        let known = Set(otherTechnologies.map { $0.lowercased() })
        return technologies.filter { known.contains($0.lowercased()) }
    }

    // MARK: - Codable

    enum CodingKeys: String, CodingKey {
        case clientId, clientName, company, title, description, technologies, status
        case createdAt, juniorId, juniorName, takenAt, milestones
    }

    /// Clave de un hito: `m1` para el primero, `m2` para el segundo, etc.
    struct MilestoneKey: CodingKey {
        let stringValue: String
        var intValue: Int? { nil }

        init(index: Int) {
            stringValue = "m\(index + 1)"
        }

        init?(stringValue: String) {
            self.stringValue = stringValue
        }

        init?(intValue: Int) {
            return nil
        }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        clientId = try container.decode(String.self, forKey: .clientId)
        clientName = try container.decode(String.self, forKey: .clientName)
        company = try container.decode(String.self, forKey: .company)
        title = try container.decode(String.self, forKey: .title)
        description = try container.decode(String.self, forKey: .description)
        technologies = try container.decode([String].self, forKey: .technologies)
        status = try container.decode(ProjectStatus.self, forKey: .status)
        createdAt = Date(timeIntervalSince1970: try container.decode(Double.self, forKey: .createdAt) / 1000)
        juniorId = try container.decodeIfPresent(String.self, forKey: .juniorId)
        juniorName = try container.decodeIfPresent(String.self, forKey: .juniorName)
        takenAt = try container.decodeIfPresent(Double.self, forKey: .takenAt)
            .map { Date(timeIntervalSince1970: $0 / 1000) }

        // Los hitos se leen en orden m1, m2, … hasta el primero que falte. Si hay claves que no
        // se leyeron (un hueco, como m1 y m3, o claves desconocidas) o no hay ninguno, el dato es inválido.
        let milestonesContainer = try container.nestedContainer(keyedBy: MilestoneKey.self, forKey: .milestones)
        var decoded: [Milestone] = []
        for index in 0..<Self.maximumMilestones {
            guard let milestone = try milestonesContainer.decodeIfPresent(Milestone.self, forKey: MilestoneKey(index: index)) else {
                break
            }
            decoded.append(milestone)
        }
        guard !decoded.isEmpty, milestonesContainer.allKeys.count == decoded.count else {
            throw DecodingError.dataCorruptedError(
                forKey: .milestones,
                in: container,
                debugDescription: "Los hitos deben ser m1…m\(Self.maximumMilestones), sin huecos ni claves extra"
            )
        }
        milestones = decoded
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(clientId, forKey: .clientId)
        try container.encode(clientName, forKey: .clientName)
        try container.encode(company, forKey: .company)
        try container.encode(title, forKey: .title)
        try container.encode(description, forKey: .description)
        try container.encode(technologies, forKey: .technologies)
        try container.encode(status, forKey: .status)
        try container.encode(UserProfile.milliseconds(from: createdAt), forKey: .createdAt)
        try container.encodeIfPresent(juniorId, forKey: .juniorId)
        try container.encodeIfPresent(juniorName, forKey: .juniorName)
        try container.encodeIfPresent(takenAt.map(UserProfile.milliseconds(from:)), forKey: .takenAt)

        guard milestones.count <= Self.maximumMilestones else {
            throw EncodingError.invalidValue(
                milestones,
                EncodingError.Context(
                    codingPath: encoder.codingPath + [CodingKeys.milestones],
                    debugDescription: "Un proyecto tiene como máximo \(Self.maximumMilestones) hitos"
                )
            )
        }
        var milestonesContainer = container.nestedContainer(keyedBy: MilestoneKey.self, forKey: .milestones)
        for (index, milestone) in milestones.enumerated() {
            try milestonesContainer.encode(milestone, forKey: MilestoneKey(index: index))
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
