//
//  Project.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 24/11/26.
//

import Foundation

/// Estado de un proyecto en `/projects/{id}/status`. El `rawValue` es el valor guardado.
/// Flujo: el cliente publica (`open`) → un mentor lo evalúa y define el stack (`evaluated`)
/// → un junior lo toma (`inProgress`) → se liberan todos los hitos (`completed`).
nonisolated enum ProjectStatus: String, CaseIterable, Codable, Sendable {
    /// Publicado por el cliente, esperando que un mentor lo evalúe.
    case open
    /// Un mentor se asignó y definió el stack; espera que un junior lo tome.
    case evaluated
    /// Un junior lo tomó y está trabajando en los hitos.
    case inProgress
    /// Todos los hitos se liberaron.
    case completed

    var title: String {
        switch self {
        case .open: return "Esperando mentor"
        case .evaluated: return "Evaluado, esperando junior"
        case .inProgress: return "En curso"
        case .completed: return "Terminado"
        }
    }

    /// true si el estado exige un mentor asignado y su stack.
    var requiresMentor: Bool { self != .open }

    /// true si el estado exige un junior asignado.
    var requiresJunior: Bool { self == .inProgress || self == .completed }
}

/// Estado del pago en custodia (escrow) de un hito. Los pagos de DevTándem son simulados.
/// El `rawValue` es el valor guardado en `milestones/mN/status`.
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
/// clientId, clientName, company, title, description, status, createdAt (milisegundos),
/// mentorId?, mentorName?, techStack?: { techId: true, … },
/// juniorId?, juniorName?, takenAt? (milisegundos),
/// milestones: { m1: { title, description, amount, status }, m2: …, … m5 }
/// ```
/// Los hitos se guardan con claves fijas `m1…m5` y el stack como mapa `{techId: true}` (no como arrays),
/// para que las reglas de seguridad puedan validar cada clave y su cantidad.
nonisolated struct ProjectRecord: Codable, Equatable, Sendable {
    let clientId: String
    let clientName: String
    let company: String
    let title: String
    let description: String
    let status: ProjectStatus
    let createdAt: Date
    let mentorId: String?
    let mentorName: String?
    /// Ids del banco de tecnologías, en el orden del banco. Vacío mientras el proyecto está `open`.
    let techStack: [String]
    let juniorId: String?
    let juniorName: String?
    let takenAt: Date?
    let milestones: [Milestone]

    /// Máximo de hitos por proyecto: tantas claves como `m1…m5` existen en las reglas.
    static let maximumMilestones = 5
    /// Máximo de tecnologías del stack. Las reglas cuentan las claves con el mismo límite.
    static let maximumTechStack = 8

    init(
        clientId: String,
        clientName: String,
        company: String,
        title: String,
        description: String,
        status: ProjectStatus,
        createdAt: Date,
        mentorId: String? = nil,
        mentorName: String? = nil,
        techStack: [String] = [],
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
        self.status = status
        self.createdAt = createdAt
        self.mentorId = mentorId
        self.mentorName = mentorName
        self.techStack = TechnologyBank.sortedIDs(techStack)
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

    /// Tecnologías del stack que también están en la lista dada: ids, nombres o alias del banco
    /// (un perfil antiguo pudo guardar "Swift" en lugar de "swift"). Se devuelven en el orden del stack.
    func sharedTechnologies(with otherTechnologies: [String]) -> [Technology] {
        let known = Set(otherTechnologies.compactMap { TechnologyBank.resolve($0)?.id })
        return techStack.filter { known.contains($0) }.compactMap(TechnologyBank.technology(id:))
    }

    // MARK: - Codable

    enum CodingKeys: String, CodingKey {
        case clientId, clientName, company, title, description, status, createdAt
        case mentorId, mentorName, techStack
        case juniorId, juniorName, takenAt, milestones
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

    /// Clave del stack: el id de la tecnología.
    struct TechStackKey: CodingKey {
        let stringValue: String
        var intValue: Int? { nil }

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
        status = try container.decode(ProjectStatus.self, forKey: .status)
        createdAt = Date(timeIntervalSince1970: try container.decode(Double.self, forKey: .createdAt) / 1000)
        mentorId = try container.decodeIfPresent(String.self, forKey: .mentorId)
        mentorName = try container.decodeIfPresent(String.self, forKey: .mentorName)
        juniorId = try container.decodeIfPresent(String.self, forKey: .juniorId)
        juniorName = try container.decodeIfPresent(String.self, forKey: .juniorName)
        takenAt = try container.decodeIfPresent(Double.self, forKey: .takenAt)
            .map { Date(timeIntervalSince1970: $0 / 1000) }

        // Stack: solo ids del banco con valor true, entre 1 y el máximo. Si no está, queda vacío.
        if container.contains(.techStack) {
            let stackContainer = try container.nestedContainer(keyedBy: TechStackKey.self, forKey: .techStack)
            var ids: [String] = []
            for key in stackContainer.allKeys {
                let isTrue = try stackContainer.decode(Bool.self, forKey: key)
                guard isTrue, TechnologyBank.technology(id: key.stringValue) != nil else {
                    throw DecodingError.dataCorruptedError(
                        forKey: .techStack,
                        in: container,
                        debugDescription: "El stack solo admite ids del banco con valor true"
                    )
                }
                ids.append(key.stringValue)
            }
            guard (1...Self.maximumTechStack).contains(ids.count) else {
                throw DecodingError.dataCorruptedError(
                    forKey: .techStack,
                    in: container,
                    debugDescription: "El stack tiene entre 1 y \(Self.maximumTechStack) tecnologías"
                )
            }
            techStack = TechnologyBank.sortedIDs(ids)
        } else {
            techStack = []
        }

        // Cada estado exige los datos de quienes ya intervinieron.
        if status.requiresMentor, mentorId == nil || mentorName == nil || techStack.isEmpty {
            throw DecodingError.dataCorruptedError(
                forKey: .status,
                in: container,
                debugDescription: "El estado \(status.rawValue) exige mentorId, mentorName y techStack"
            )
        }
        if status.requiresJunior, juniorId == nil || juniorName == nil || takenAt == nil {
            throw DecodingError.dataCorruptedError(
                forKey: .status,
                in: container,
                debugDescription: "El estado \(status.rawValue) exige juniorId, juniorName y takenAt"
            )
        }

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
        try container.encode(status, forKey: .status)
        try container.encode(UserProfile.milliseconds(from: createdAt), forKey: .createdAt)
        try container.encodeIfPresent(mentorId, forKey: .mentorId)
        try container.encodeIfPresent(mentorName, forKey: .mentorName)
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
            try container.encode(Self.techStackValue(techStack), forKey: .techStack)
        }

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

    /// Forma guardada del stack: `{techId: true}`. La usan la codificación y `ProjectRepository.evaluate`.
    static func techStackValue(_ ids: [String]) -> [String: Bool] {
        Dictionary(uniqueKeysWithValues: Set(ids).map { ($0, true) })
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
