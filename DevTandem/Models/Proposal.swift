//
//  Proposal.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 2/12/26.
//

import Foundation

/// Propuesta de un senior para un proyecto abierto, en `/proposals/{projectId}/{mentorId}`.
/// Cada senior envía una sola por proyecto (la clave es su uid) y puede editarla o retirarla
/// mientras el proyecto esté `open`. Cuando el cliente la acepta, es vinculante.
///
/// JSON que produce (contrato de datos):
/// ```
/// mentorName, message, techStack { techId: true },
/// milestones { m1: { title, complexity, estimatedDays, amount }, … m5 },
/// price (suma de los montos), totalDays (suma de los días), createdAt (ms), updatedAt (ms)
/// ```
/// `price` y `totalDays` se calculan al codificar; al leer se comprueba que coincidan con los hitos.
nonisolated struct ProposalRecord: Codable, Equatable, Sendable {
    let mentorName: String
    let message: String
    /// Ids del banco, en el orden del banco: de 1 a 8, con al menos uno iOS.
    let techStack: [String]
    let milestones: [MilestonePlan]
    let createdAt: Date
    let updatedAt: Date

    init(
        mentorName: String,
        message: String,
        techStack: [String],
        milestones: [MilestonePlan],
        createdAt: Date,
        updatedAt: Date
    ) {
        self.mentorName = mentorName
        self.message = message
        self.techStack = TechnologyBank.sortedIDs(techStack)
        self.milestones = milestones
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    /// Precio total: la suma de los montos de los hitos.
    var price: Int {
        milestones.reduce(0) { $0 + $1.amount }
    }

    /// Duración estimada: la suma de los días de los hitos.
    var totalDays: Int {
        milestones.reduce(0) { $0 + $1.estimatedDays }
    }

    var priceBreakdown: PriceBreakdown {
        PriceBreakdown(total: price)
    }

    // MARK: - Codable

    enum CodingKeys: String, CodingKey {
        case mentorName, message, techStack, milestones, price, totalDays, createdAt, updatedAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        mentorName = try container.decode(String.self, forKey: .mentorName)
        message = try container.decode(String.self, forKey: .message)
        techStack = try ContractCoding.decodeTechnologyIDs(
            in: container,
            forKey: .techStack,
            maximum: ProjectRecord.maximumTechStack
        )
        milestones = try ContractCoding.decodeMilestones(MilestonePlan.self, in: container, forKey: .milestones)
        createdAt = try ContractCoding.decodeDate(in: container, forKey: .createdAt)
        updatedAt = try ContractCoding.decodeDate(in: container, forKey: .updatedAt)

        guard try container.decode(Int.self, forKey: .price) == price else {
            throw DecodingError.dataCorruptedError(
                forKey: .price,
                in: container,
                debugDescription: "El precio debe ser la suma de los montos de los hitos"
            )
        }
        guard try container.decode(Int.self, forKey: .totalDays) == totalDays else {
            throw DecodingError.dataCorruptedError(
                forKey: .totalDays,
                in: container,
                debugDescription: "Los días totales deben ser la suma de los días de los hitos"
            )
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(mentorName, forKey: .mentorName)
        try container.encode(message, forKey: .message)
        try container.encode(ContractCoding.technologyMap(techStack), forKey: .techStack)
        try ContractCoding.encodeMilestones(milestones, in: &container, forKey: .milestones)
        try container.encode(price, forKey: .price)
        try container.encode(totalDays, forKey: .totalDays)
        try container.encode(UserProfile.milliseconds(from: createdAt), forKey: .createdAt)
        try container.encode(UserProfile.milliseconds(from: updatedAt), forKey: .updatedAt)
    }
}

/// Propuesta con su proyecto y su autor (las dos claves del nodo).
@dynamicMemberLookup
nonisolated struct Proposal: Identifiable, Equatable, Sendable {
    let projectId: String
    let mentorId: String
    let record: ProposalRecord

    /// Cada senior tiene una sola propuesta por proyecto.
    var id: String { mentorId }

    subscript<Value>(dynamicMember keyPath: KeyPath<ProposalRecord, Value>) -> Value {
        record[keyPath: keyPath]
    }
}
