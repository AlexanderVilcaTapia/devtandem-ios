//
//  ProjectCodingTests.swift
//  DevTandemTests
//
//  Created by Alexander Manuel Vilca Tapia on 24/11/26.
//

import Foundation
import Testing
@testable import DevTandem

/// Comprueba que `ProjectRecord` produce y lee exactamente el JSON del contrato de `/projects/{id}`.
struct ProjectCodingTests {

    // MARK: - Datos de prueba

    static let createdAt = Date(timeIntervalSince1970: 1_700_000_000)
    static let takenAt = Date(timeIntervalSince1970: 1_700_000_600)

    static func milestone(_ number: Int, status: EscrowStatus = .funded) -> Milestone {
        Milestone(title: "Hito \(number)", description: "Detalle \(number)", amount: 100 * number, status: status)
    }

    static let open = ProjectRecord(
        clientId: "uid-cliente",
        clientName: "Rosa Quispe",
        company: "Panadería Santa Rosita",
        title: "Tienda en línea",
        description: "Catálogo y pedidos",
        technologies: ["Swift", "Firebase"],
        status: .open,
        createdAt: createdAt,
        milestones: [milestone(1), milestone(2)]
    )

    static let taken = ProjectRecord(
        clientId: "uid-cliente",
        clientName: "Rosa Quispe",
        company: "Panadería Santa Rosita",
        title: "Tienda en línea",
        description: "Catálogo y pedidos",
        technologies: ["Swift"],
        status: .inProgress,
        createdAt: createdAt,
        juniorId: "uid-junior",
        juniorName: "Diego Mamani",
        takenAt: takenAt,
        milestones: [milestone(1, status: .released), milestone(2, status: .inReview), milestone(3)]
    )

    // MARK: - Utilidades

    private func jsonObject(_ record: ProjectRecord) throws -> [String: Any] {
        let data = try JSONEncoder().encode(record)
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private func decode(_ json: String) throws -> ProjectRecord {
        try JSONDecoder().decode(ProjectRecord.self, from: Data(json.utf8))
    }

    /// JSON válido con los hitos dados (texto del objeto `milestones`).
    private func json(milestones: String) -> String {
        """
        {"clientId":"c","clientName":"Rosa","company":"Bodega","title":"T","description":"D",
         "technologies":["Swift"],"status":"open","createdAt":1700000000000,
         "milestones":\(milestones)}
        """
    }

    private let milestoneJSON = #"{"title":"H","description":"","amount":100,"status":"funded"}"#

    // MARK: - Ida y vuelta

    @Test("Codificar y decodificar devuelve el mismo proyecto", arguments: [open, taken])
    func roundTrip(record: ProjectRecord) throws {
        let data = try JSONEncoder().encode(record)
        #expect(try JSONDecoder().decode(ProjectRecord.self, from: data) == record)
    }

    // MARK: - Claves del contrato

    @Test("Proyecto abierto: claves del contrato, sin datos del junior")
    func openProjectKeys() throws {
        let object = try jsonObject(Self.open)
        #expect(Set(object.keys) == [
            "clientId", "clientName", "company", "title", "description",
            "technologies", "status", "createdAt", "milestones"
        ])
        #expect(object["status"] as? String == "open")
        #expect(object["createdAt"] as? Int64 == 1_700_000_000_000)
    }

    @Test("Proyecto tomado: guarda juniorId, juniorName y takenAt en milisegundos")
    func takenProjectKeys() throws {
        let object = try jsonObject(Self.taken)
        #expect(object["juniorId"] as? String == "uid-junior")
        #expect(object["juniorName"] as? String == "Diego Mamani")
        #expect(object["takenAt"] as? Int64 == 1_700_000_600_000)
        #expect(object["status"] as? String == "inProgress")
    }

    @Test("Los hitos se guardan como m1, m2, … con sus campos y estado")
    func milestoneKeys() throws {
        let milestones = try #require(try jsonObject(Self.taken)["milestones"] as? [String: Any])
        #expect(Set(milestones.keys) == ["m1", "m2", "m3"])

        let first = try #require(milestones["m1"] as? [String: Any])
        #expect(Set(first.keys) == ["title", "description", "amount", "status"])
        #expect(first["amount"] as? Int == 100)
        #expect(first["status"] as? String == "released")
        #expect((milestones["m2"] as? [String: Any])?["status"] as? String == "inReview")
    }

    // MARK: - Lectura

    @Test("Los hitos se leen en orden aunque el JSON los traiga desordenados")
    func milestonesOrder() throws {
        let record = try decode(json(milestones: """
            {"m3":{"title":"C","description":"","amount":300,"status":"funded"},
             "m1":{"title":"A","description":"","amount":100,"status":"funded"},
             "m2":{"title":"B","description":"","amount":200,"status":"funded"}}
            """))
        #expect(record.milestones.map(\.title) == ["A", "B", "C"])
    }

    @Test("Hitos inválidos: vacío, con hueco, con claves extra o más de cinco", arguments: [
        "{}",
        #"{"m1":M,"m3":M}"#,
        #"{"m1":M,"extra":M}"#,
        #"{"m1":M,"m2":M,"m3":M,"m4":M,"m5":M,"m6":M}"#
    ])
    func invalidMilestones(template: String) {
        let milestones = template.replacingOccurrences(of: "M", with: milestoneJSON)
        #expect(throws: DecodingError.self) {
            try decode(json(milestones: milestones))
        }
    }

    @Test("Sin el nodo de hitos, el proyecto no se puede leer")
    func missingMilestones() {
        let json = """
            {"clientId":"c","clientName":"R","company":"B","title":"T","description":"D",
             "technologies":["Swift"],"status":"open","createdAt":1}
            """
        #expect(throws: DecodingError.self) {
            try decode(json)
        }
    }

    @Test("Un estado desconocido no se acepta")
    func unknownStatus() {
        let json = json(milestones: #"{"m1":{"title":"H","description":"","amount":100,"status":"paid"}}"#)
        #expect(throws: DecodingError.self) {
            try decode(json)
        }
    }

    @Test("No se puede codificar un proyecto con más de cinco hitos")
    func tooManyMilestonesToEncode() {
        let record = ProjectRecord(
            clientId: "c", clientName: "R", company: "B", title: "T", description: "D",
            technologies: ["Swift"], status: .open, createdAt: Self.createdAt,
            milestones: (1...6).map { Self.milestone($0) }
        )
        #expect(throws: EncodingError.self) {
            try JSONEncoder().encode(record)
        }
    }

    // MARK: - Valores guardados y derivados

    @Test("Los rawValue de los estados son las claves del contrato")
    func rawValues() {
        #expect(ProjectStatus.allCases.map(\.rawValue) == ["open", "inProgress", "completed"])
        #expect(EscrowStatus.allCases.map(\.rawValue) == ["funded", "inReview", "released"])
    }

    @Test("Total, hitos liberados y avance")
    func derivedValues() {
        #expect(Self.taken.totalAmount == 600)
        #expect(Self.taken.releasedCount == 1)
        #expect(abs(Self.taken.progress - 1.0 / 3.0) < 0.000_1)
        #expect(Self.open.progress == 0)
    }

    @Test("Tecnologías compartidas sin distinguir mayúsculas")
    func sharedTechnologies() {
        #expect(Self.open.sharedTechnologies(with: ["swift", "Kotlin"]) == ["Swift"])
        #expect(Self.open.sharedTechnologies(with: []).isEmpty)
    }

    @Test("Project expone los campos del registro y su id")
    func projectForwardsRecord() {
        let project = Project(id: "-Nabc", record: Self.taken)
        #expect(project.id == "-Nabc")
        #expect(project.title == "Tienda en línea")
        #expect(project.juniorName == "Diego Mamani")
        #expect(project.totalAmount == 600)
    }
}
