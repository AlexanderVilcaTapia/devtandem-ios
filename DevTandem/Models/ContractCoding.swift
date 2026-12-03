//
//  ContractCoding.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 2/12/26.
//

import Foundation

/// Clave dinámica para los mapas del contrato: hitos `m1…m5` y stacks `{techId: true}`.
nonisolated struct ContractKey: CodingKey {
    let stringValue: String
    var intValue: Int? { nil }

    init(_ stringValue: String) {
        self.stringValue = stringValue
    }

    init?(stringValue: String) {
        self.stringValue = stringValue
    }

    init?(intValue: Int) {
        return nil
    }

    /// Clave de un hito: `m1` para el primero (índice 0), `m2` para el segundo, etc.
    static func milestone(_ index: Int) -> ContractKey {
        ContractKey("m\(index + 1)")
    }
}

/// Lectura y escritura de los mapas que comparten proyectos, propuestas y postulaciones.
/// Se guardan como mapas (no como arrays) para que las reglas de seguridad puedan validar
/// cada clave: los hitos con claves fijas `m1…m5` y los stacks como `{techId: true}`.
nonisolated enum ContractCoding {
    /// Máximo de hitos: tantas claves como `m1…m5` existen en las reglas.
    static let maximumMilestones = 5

    // MARK: - Hitos

    /// Lee los hitos en orden `m1, m2, …` hasta el primero que falte. Si hay claves que no se leyeron
    /// (un hueco, como m1 y m3, o claves desconocidas) o no hay ninguno, el dato es inválido.
    static func decodeMilestones<Element: Decodable, Key: CodingKey>(
        _ type: Element.Type,
        in container: KeyedDecodingContainer<Key>,
        forKey key: Key
    ) throws -> [Element] {
        let milestones = try container.nestedContainer(keyedBy: ContractKey.self, forKey: key)
        var decoded: [Element] = []
        for index in 0..<maximumMilestones {
            guard let milestone = try milestones.decodeIfPresent(Element.self, forKey: .milestone(index)) else {
                break
            }
            decoded.append(milestone)
        }
        guard !decoded.isEmpty, milestones.allKeys.count == decoded.count else {
            throw DecodingError.dataCorruptedError(
                forKey: key,
                in: container,
                debugDescription: "Los hitos deben ser m1…m\(maximumMilestones), sin huecos ni claves extra"
            )
        }
        return decoded
    }

    /// Escribe los hitos como `m1, m2, …`. Más de cinco no caben en el contrato.
    static func encodeMilestones<Element: Encodable, Key: CodingKey>(
        _ milestones: [Element],
        in container: inout KeyedEncodingContainer<Key>,
        forKey key: Key
    ) throws {
        guard (1...maximumMilestones).contains(milestones.count) else {
            throw EncodingError.invalidValue(
                milestones,
                EncodingError.Context(
                    codingPath: container.codingPath + [key],
                    debugDescription: "Se guardan de 1 a \(maximumMilestones) hitos"
                )
            )
        }
        var nested = container.nestedContainer(keyedBy: ContractKey.self, forKey: key)
        for (index, milestone) in milestones.enumerated() {
            try nested.encode(milestone, forKey: .milestone(index))
        }
    }

    // MARK: - Stacks

    /// Lee un stack `{techId: true}`: solo ids del banco con valor true, entre 1 y `maximum`.
    /// Devuelve los ids en el orden del banco.
    static func decodeTechnologyIDs<Key: CodingKey>(
        in container: KeyedDecodingContainer<Key>,
        forKey key: Key,
        maximum: Int
    ) throws -> [String] {
        let stack = try container.nestedContainer(keyedBy: ContractKey.self, forKey: key)
        var ids: [String] = []
        for technologyKey in stack.allKeys {
            let isTrue = try stack.decode(Bool.self, forKey: technologyKey)
            guard isTrue, TechnologyBank.technology(id: technologyKey.stringValue) != nil else {
                throw DecodingError.dataCorruptedError(
                    forKey: key,
                    in: container,
                    debugDescription: "El stack solo admite ids del banco con valor true"
                )
            }
            ids.append(technologyKey.stringValue)
        }
        guard (1...maximum).contains(ids.count) else {
            throw DecodingError.dataCorruptedError(
                forKey: key,
                in: container,
                debugDescription: "El stack tiene entre 1 y \(maximum) tecnologías"
            )
        }
        return TechnologyBank.sortedIDs(ids)
    }

    /// Forma guardada de un stack: `{techId: true}`.
    static func technologyMap(_ ids: [String]) -> [String: Bool] {
        Dictionary(uniqueKeysWithValues: Set(ids).map { ($0, true) })
    }

    // MARK: - Fechas

    /// Las fechas se guardan en milisegundos desde 1970 (como `ServerValue.timestamp()`).
    static func decodeDate<Key: CodingKey>(in container: KeyedDecodingContainer<Key>, forKey key: Key) throws -> Date {
        Date(timeIntervalSince1970: try container.decode(Double.self, forKey: key) / 1000)
    }
}
