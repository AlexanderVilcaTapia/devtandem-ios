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
        Milestone(title: "Hito \(number)", complexity: .medium, estimatedDays: 5 * number, amount: 100 * number, escrowStatus: status)
    }

    static let open = ProjectRecord(
        clientId: "uid-cliente",
        clientName: "Rosa Quispe",
        company: "Panadería Santa Rosita",
        title: "Tienda en línea",
        description: "Catálogo y pedidos",
        referenceBudget: 1_500,
        status: .open,
        createdAt: createdAt
    )

    static let taken = ProjectRecord(
        clientId: "uid-cliente",
        clientName: "Rosa Quispe",
        company: "Panadería Santa Rosita",
        title: "Tienda en línea",
        description: "Catálogo y pedidos",
        referenceBudget: 1_500,
        status: .inProgress,
        createdAt: createdAt,
        mentorId: "uid-mentor",
        mentorName: "Carmen Rojas",
        techStack: ["firebase", "swift"],
        price: 600,
        milestones: [milestone(1, status: .released), milestone(2, status: .inReview), milestone(3)],
        juniorId: "uid-junior",
        juniorName: "Diego Mamani",
        takenAt: takenAt
    )

    // MARK: - Utilidades

    private func jsonObject(_ record: ProjectRecord) throws -> [String: Any] {
        let data = try JSONEncoder().encode(record)
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private func decode(_ json: String) throws -> ProjectRecord {
        try JSONDecoder().decode(ProjectRecord.self, from: Data(json.utf8))
    }

    /// JSON válido de un proyecto con senior asignado, con los hitos dados (texto del objeto `milestones`)
    /// y el precio dado.
    private func json(milestones: String, price: Int = 100, status: String = "evaluated") -> String {
        """
        {"clientId":"c","clientName":"Rosa","company":"Bodega","title":"T","description":"D",
         "referenceBudget":500,"status":"\(status)","createdAt":1700000000000,
         "mentorId":"m","mentorName":"Carmen","techStack":{"swift":true},"price":\(price),
         "milestones":\(milestones)}
        """
    }

    private let milestoneJSON = #"{"title":"H","complexity":"low","estimatedDays":3,"amount":100,"escrowStatus":"funded"}"#

    // MARK: - Ida y vuelta

    @Test("Codificar y decodificar devuelve el mismo proyecto", arguments: [open, taken])
    func roundTrip(record: ProjectRecord) throws {
        let data = try JSONEncoder().encode(record)
        #expect(try JSONDecoder().decode(ProjectRecord.self, from: data) == record)
    }

    // MARK: - Claves del contrato

    @Test("Proyecto abierto: claves del contrato, sin senior, sin precio, sin hitos y sin junior")
    func openProjectKeys() throws {
        let object = try jsonObject(Self.open)
        #expect(Set(object.keys) == [
            "clientId", "clientName", "company", "title", "description",
            "referenceBudget", "status", "createdAt"
        ])
        #expect(object["status"] as? String == "open")
        #expect(object["referenceBudget"] as? Int == 1_500)
        #expect(object["createdAt"] as? Int64 == 1_700_000_000_000)
    }

    @Test("Proyecto tomado: guarda juniorId, juniorName y takenAt en milisegundos")
    func takenProjectKeys() throws {
        let object = try jsonObject(Self.taken)
        #expect(object["juniorId"] as? String == "uid-junior")
        #expect(object["juniorName"] as? String == "Diego Mamani")
        #expect(object["takenAt"] as? Int64 == 1_700_000_600_000)
        #expect(object["status"] as? String == "inProgress")
        #expect(object["price"] as? Int == 600)
        #expect(object["techStack"] as? [String: Bool] == ["firebase": true, "swift": true])
    }

    @Test("Los hitos se guardan como m1, m2, … con sus campos y estado de custodia")
    func milestoneKeys() throws {
        let milestones = try #require(try jsonObject(Self.taken)["milestones"] as? [String: Any])
        #expect(Set(milestones.keys) == ["m1", "m2", "m3"])

        let first = try #require(milestones["m1"] as? [String: Any])
        #expect(Set(first.keys) == ["title", "complexity", "estimatedDays", "amount", "escrowStatus"])
        #expect(first["amount"] as? Int == 100)
        #expect(first["estimatedDays"] as? Int == 5)
        #expect(first["complexity"] as? String == "medium")
        #expect(first["escrowStatus"] as? String == "released")
        #expect((milestones["m2"] as? [String: Any])?["escrowStatus"] as? String == "inReview")
    }

    // MARK: - Lectura

    @Test("Los hitos se leen en orden aunque el JSON los traiga desordenados")
    func milestonesOrder() throws {
        let record = try decode(json(milestones: """
            {"m3":{"title":"C","complexity":"high","estimatedDays":3,"amount":300,"escrowStatus":"funded"},
             "m1":{"title":"A","complexity":"low","estimatedDays":1,"amount":100,"escrowStatus":"funded"},
             "m2":{"title":"B","complexity":"medium","estimatedDays":2,"amount":200,"escrowStatus":"funded"}}
            """, price: 600))
        #expect(record.milestones.map(\.title) == ["A", "B", "C"])
        #expect(record.milestones.map(\.complexity) == [.low, .medium, .high])
        #expect(record.totalDays == 6)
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

    @Test("Registros con la forma anterior o incompletos no se pueden leer", arguments: [
        // Forma anterior: hitos con descripción y estado, sin presupuesto de referencia.
        #"{"clientId":"c","clientName":"R","company":"B","title":"T","description":"D","status":"open","createdAt":1,"milestones":{"m1":{"title":"H","description":"","amount":100,"status":"funded"}}}"#,
        // Con senior asignado pero sin hitos.
        #"{"clientId":"c","clientName":"R","company":"B","title":"T","description":"D","referenceBudget":500,"status":"evaluated","createdAt":1,"mentorId":"m","mentorName":"C","techStack":{"swift":true},"price":100}"#,
        // Abierto pero con precio.
        #"{"clientId":"c","clientName":"R","company":"B","title":"T","description":"D","referenceBudget":500,"status":"open","createdAt":1,"price":100}"#
    ])
    func missingMilestones(json: String) {
        #expect(throws: DecodingError.self) {
            try decode(json)
        }
    }

    @Test("Un estado o complejidad desconocidos, o un precio que no suma, no se aceptan")
    func unknownStatus() {
        let invalid = [
            json(milestones: #"{"m1":{"title":"H","complexity":"low","estimatedDays":1,"amount":100,"escrowStatus":"paid"}}"#),
            json(milestones: #"{"m1":{"title":"H","complexity":"huge","estimatedDays":1,"amount":100,"escrowStatus":"funded"}}"#),
            json(milestones: "{\"m1\":\(milestoneJSON)}", price: 999),
            json(milestones: "{\"m1\":\(milestoneJSON)}", status: "completed")
        ]
        for json in invalid {
            #expect(throws: DecodingError.self) {
                try decode(json)
            }
        }
    }

    @Test("No se puede codificar un proyecto con más de cinco hitos")
    func tooManyMilestonesToEncode() {
        let record = ProjectRecord(
            clientId: "c", clientName: "R", company: "B", title: "T", description: "D",
            referenceBudget: 500, status: .evaluated, createdAt: Self.createdAt,
            mentorId: "m", mentorName: "C", techStack: ["swift"], price: 2_100,
            milestones: (1...6).map { Self.milestone($0) }
        )
        #expect(throws: EncodingError.self) {
            try JSONEncoder().encode(record)
        }
    }

    // MARK: - Valores guardados y derivados

    @Test("Los rawValue de los estados y complejidades son las claves del contrato")
    func rawValues() {
        #expect(ProjectStatus.allCases.map(\.rawValue) == ["open", "evaluated", "inProgress"])
        #expect(EscrowStatus.allCases.map(\.rawValue) == ["funded", "inReview", "released"])
        #expect(MilestoneComplexity.allCases.map(\.rawValue) == ["low", "medium", "high"])
    }

    @Test("Precio con reparto 60/20/20, hitos liberados y avance")
    func derivedValues() {
        #expect(Self.taken.priceBreakdown == PriceBreakdown(total: 600))
        #expect(Self.taken.totalDays == 30)
        #expect(Self.taken.releasedCount == 1)
        #expect(abs(Self.taken.progress - 1.0 / 3.0) < 0.000_1)
        #expect(Self.open.progress == 0)
        #expect(Self.open.priceBreakdown == nil)

        // Enteros: junior y senior se redondean hacia abajo y la plataforma se queda con el resto.
        let breakdown = PriceBreakdown(total: 1_999)
        let parts: [Int] = [breakdown.junior, breakdown.senior, breakdown.platform]
        #expect(parts == [1_199, 399, 401])
        let exact = PriceBreakdown(total: 1_000)
        let exactParts: [Int] = [exact.junior, exact.senior, exact.platform]
        #expect(exactParts == [600, 200, 200])
    }

    @Test("Tecnologías compartidas con el perfil, por id o por nombre")
    func sharedTechnologies() {
        #expect(Self.taken.sharedTechnologies(with: ["Swift", "kotlin"]).map(\.id) == ["swift"])
        #expect(Self.taken.sharedTechnologies(with: []).isEmpty)
    }

    @Test("Project expone los campos del registro y su id")
    func projectForwardsRecord() {
        let project = Project(id: "-Nabc", record: Self.taken)
        #expect(project.id == "-Nabc")
        #expect(project.title == "Tienda en línea")
        #expect(project.juniorName == "Diego Mamani")
        #expect(project.price == 600)
    }
}
