//
//  Application.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 2/12/26.
//

import Foundation

/// Copia del perfil del junior al momento de postular: lo que ve el senior para elegir.
/// Las reglas exigen que coincida con el perfil guardado (experiencia, GitHub y tecnologías).
nonisolated struct ApplicationSnapshot: Codable, Equatable, Sendable {
    /// Ids del banco, en el orden del banco: todas las tecnologías del perfil.
    let technologies: [String]
    let experience: JuniorExperience
    /// Enlace normalizado `https://github.com/usuario`.
    let github: String

    init(technologies: [String], experience: JuniorExperience, github: String) {
        self.technologies = TechnologyBank.sortedIDs(technologies)
        self.experience = experience
        self.github = github
    }

    enum CodingKeys: String, CodingKey {
        case technologies, experience, github
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        technologies = try ContractCoding.decodeTechnologyIDs(
            in: container,
            forKey: .technologies,
            maximum: FieldValidators.maximumTechnologies
        )
        experience = try container.decode(JuniorExperience.self, forKey: .experience)
        github = try container.decode(String.self, forKey: .github)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(ContractCoding.technologyMap(technologies), forKey: .technologies)
        try container.encode(experience, forKey: .experience)
        try container.encode(github, forKey: .github)
    }
}

/// Postulación de un junior a un proyecto con senior asignado, en `/applications/{projectId}/{juniorId}`.
/// El junior puede retirarla mientras el senior no elija; el senior elige a uno de los postulantes.
///
/// JSON que produce (contrato de datos):
/// ```
/// juniorName, message? (opcional), snapshot { technologies { techId: true }, experience, github }, createdAt (ms)
/// ```
nonisolated struct ApplicationRecord: Codable, Equatable, Sendable {
    let juniorName: String
    /// Mensaje opcional para el senior (nil si el junior no escribió nada).
    let message: String?
    let snapshot: ApplicationSnapshot
    let createdAt: Date

    init(juniorName: String, message: String?, snapshot: ApplicationSnapshot, createdAt: Date) {
        self.juniorName = juniorName
        self.message = message
        self.snapshot = snapshot
        self.createdAt = createdAt
    }

    enum CodingKeys: String, CodingKey {
        case juniorName, message, snapshot, createdAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        juniorName = try container.decode(String.self, forKey: .juniorName)
        message = try container.decodeIfPresent(String.self, forKey: .message)
        snapshot = try container.decode(ApplicationSnapshot.self, forKey: .snapshot)
        createdAt = try ContractCoding.decodeDate(in: container, forKey: .createdAt)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(juniorName, forKey: .juniorName)
        try container.encodeIfPresent(message, forKey: .message)
        try container.encode(snapshot, forKey: .snapshot)
        try container.encode(UserProfile.milliseconds(from: createdAt), forKey: .createdAt)
    }
}

/// Postulación con su proyecto y su autor (las dos claves del nodo).
@dynamicMemberLookup
nonisolated struct Application: Identifiable, Equatable, Sendable {
    let projectId: String
    let juniorId: String
    let record: ApplicationRecord

    /// Cada junior postula una sola vez por proyecto.
    var id: String { juniorId }

    subscript<Value>(dynamicMember keyPath: KeyPath<ApplicationRecord, Value>) -> Value {
        record[keyPath: keyPath]
    }
}
