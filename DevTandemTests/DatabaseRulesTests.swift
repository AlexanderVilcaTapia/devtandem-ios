//
//  DatabaseRulesTests.swift
//  DevTandemTests
//
//  Created by Alexander Manuel Vilca Tapia on 24/11/26.
//

import Foundation
import Testing
@testable import DevTandem

/// Comprueba que firebase/database.rules.json siga alineado con la app: cada `rawValue` de los enums
/// aparece en su regla y los límites son los mismos que usa `FieldValidators`.
/// Si se agrega una opción a un enum y no se regeneran las reglas, esta prueba falla.
struct DatabaseRulesTests {

    /// Ruta del archivo de reglas, a partir de la ubicación de este archivo de pruebas.
    private static let rulesURL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()      // DevTandemTests/
        .deletingLastPathComponent()      // raíz del repositorio
        .appendingPathComponent("firebase/database.rules.json")

    /// Nodo `/users/$uid` de las reglas.
    private func profileRules() throws -> [String: Any] {
        let data = try Data(contentsOf: Self.rulesURL)
        let json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let rules = try #require(json["rules"] as? [String: Any])
        let users = try #require(rules["users"] as? [String: Any])
        return try #require(users["$uid"] as? [String: Any])
    }

    /// Texto de `.validate` en una ruta dentro de `/users/$uid` (por ejemplo `["client", "industry"]`).
    private func validateRule(at path: [String]) throws -> String {
        var node = try profileRules()
        for key in path {
            node = try #require(node[key] as? [String: Any], "No existe la regla \(path.joined(separator: "/"))")
        }
        return try #require(node[".validate"] as? String)
    }

    /// Exige exactamente las opciones del enum, en su orden: `/^(a|b|c)$/`.
    private func expectOptions<Option: RawRepresentable & CaseIterable>(
        _ type: Option.Type, at path: [String]
    ) throws where Option.RawValue == String {
        let rule = try validateRule(at: path)
        let rawValues = Option.allCases.map(\.rawValue)
        let alternation = "/^(" + rawValues.joined(separator: "|") + ")$/"
        #expect(rule.contains(alternation), "La regla \(path) no coincide con \(Option.self): se esperaba \(alternation)")
        for rawValue in rawValues {
            #expect(rule.contains(rawValue), "Falta \(rawValue) de \(Option.self) en \(path)")
        }
    }

    @Test("El archivo de reglas existe y es JSON válido")
    func fileIsValidJSON() throws {
        let data = try Data(contentsOf: Self.rulesURL)
        _ = try JSONSerialization.jsonObject(with: data)
    }

    @Test("Cada rawValue de los enums aparece en su regla")
    func enumsMatchRules() throws {
        try expectOptions(UserRole.self, at: ["role"])
        try expectOptions(ClientIndustry.self, at: ["client", "industry"])
        try expectOptions(ProjectType.self, at: ["client", "projectType"])
        try expectOptions(CompanySize.self, at: ["client", "companySize"])
        try expectOptions(JuniorExperience.self, at: ["junior", "experience"])
        try expectOptions(WeeklyAvailability.self, at: ["junior", "availability"])
        try expectOptions(MentorExperience.self, at: ["mentor", "experience"])
        try expectOptions(ReviewAvailability.self, at: ["mentor", "availability"])
    }

    @Test("Cada rol tiene su bloque en las reglas")
    func everyRoleHasBlock() throws {
        let rules = try profileRules()
        for role in UserRole.allCases {
            #expect(rules[role.rawValue] is [String: Any], "Falta el bloque \(role.rawValue)")
        }
    }

    @Test("Los límites de las reglas son los mismos que valida la app")
    func limitsMatchValidators() throws {
        #expect(try validateRule(at: ["name"]).contains("length <= \(FieldValidators.maximumNameLength)"))
        #expect(try validateRule(at: ["client", "company"]).contains("length <= \(FieldValidators.maximumCompanyLength)"))
        #expect(try validateRule(at: ["mentor", "inviteCode"]).contains("length <= \(FieldValidators.maximumInviteCodeLength)"))
        for role in ["junior", "mentor"] {
            #expect(try validateRule(at: [role, "technologies"]).contains("!newData.hasChild('\(FieldValidators.maximumTechnologies)')"))
            #expect(try validateRule(at: [role, "technologies", "$index"]).contains("length <= \(FieldValidators.maximumTechnologyLength)"))
            #expect(try validateRule(at: [role, "githubURL"]).contains("beginsWith('\(FieldValidators.gitHubProfilePrefix)')"))
        }
        // Foto de perfil: el mismo campo del modelo, JPEG en base64 y el mismo largo máximo.
        let photo = try validateRule(at: [UserProfile.CodingKeys.photoBase64.rawValue])
        #expect(photo.contains("beginsWith('\(ProfilePhoto.jpegBase64Prefix)')"))
        #expect(photo.contains("length <= \(ProfilePhoto.maximumBase64Length)"))
    }

    @Test("El código de invitación se valida contra /inviteCodes al crear; correo, rol, fecha y código no cambian después")
    func inviteCodeCheckedInRules() throws {
        let rule = try validateRule(at: ["mentor", "inviteCode"])
        #expect(rule.contains("root.child('inviteCodes/' + newData.val()).val() == true"))
        #expect(rule.contains("(data.exists() && newData.val() == data.val())"))
        for field in ["email", "role"] {
            #expect(try validateRule(at: [field]).contains("(!data.exists() || newData.val() == data.val())"), "\(field) debe ser inmutable")
        }
        #expect(try validateRule(at: ["createdAt"]).contains("(data.exists() && newData.val() == data.val())"))
    }

    // MARK: - Proyectos

    /// Nodo `/projects` de las reglas.
    private func projectsNode() throws -> [String: Any] {
        let data = try Data(contentsOf: Self.rulesURL)
        let json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let rules = try #require(json["rules"] as? [String: Any])
        return try #require(rules[ProjectQueries.path] as? [String: Any], "No existe la regla /projects")
    }

    /// Texto de una regla (`.validate` por defecto) en una ruta dentro de `/projects/$projectId`.
    private func projectRule(at path: [String], key: String = ".validate") throws -> String {
        var node = try #require(try projectsNode()["$projectId"] as? [String: Any])
        for component in path {
            node = try #require(node[component] as? [String: Any], "No existe la regla projects/\(path.joined(separator: "/"))")
        }
        return try #require(node[key] as? String)
    }

    @Test("Los estados de proyecto y de custodia coinciden con los enums")
    func projectEnumsMatchRules() throws {
        let projectStatus = try projectRule(at: ["status"])
        #expect(projectStatus.contains("/^(" + ProjectStatus.allCases.map(\.rawValue).joined(separator: "|") + ")$/"))
        for key in (1...ProjectLimits.maximumMilestones).map({ "m\($0)" }) {
            let escrow = try projectRule(at: ["milestones", key, "status"])
            #expect(escrow.contains("/^(" + EscrowStatus.allCases.map(\.rawValue).joined(separator: "|") + ")$/"))
            #expect(escrow.contains("newData.val() == '\(EscrowStatus.funded.rawValue)'"), "Al crear, el hito \(key) debe empezar en custodia")
        }
    }

    /// Texto que la regla de lectura exige para una consulta de la app: campo, valor y límite.
    private func expectedClause(_ query: ProjectQuery, value: String) throws -> String {
        let limit = try #require(query.limitToFirst, "Toda consulta de la app lleva límite")
        return "query.orderByChild == '\(query.orderByChild)' && query.equalTo == \(value)"
            + " && query.limitToFirst != null && query.limitToFirst <= \(limit)"
    }

    @Test("La regla de lectura de /projects permite exactamente las consultas de la app")
    func projectQueriesMatchRules() throws {
        let read = try #require(try projectsNode()[".read"] as? String)

        // Consultas por uid: el valor de la regla es auth.uid.
        for query in [ProjectQueries.client(uid: "x"), ProjectQueries.mentor(uid: "x"), ProjectQueries.junior(uid: "x")] {
            #expect(read.contains(try expectedClause(query, value: "auth.uid")), "Falta la consulta por \(query.orderByChild)")
        }

        // Consultas por estado: solo el rol que corresponde.
        let mentorOpen = try expectedClause(ProjectQueries.mentorOpen, value: "'\(ProjectQueries.mentorOpen.equalTo)'")
        #expect(read.contains(mentorOpen + " && root.child('users/' + auth.uid + '/role').val() == 'mentor'"),
                "Solo los mentores ven los proyectos abiertos")
        let juniorAvailable = try expectedClause(ProjectQueries.juniorAvailable, value: "'\(ProjectQueries.juniorAvailable.equalTo)'")
        #expect(read.contains(juniorAvailable + " && root.child('users/' + auth.uid + '/role').val() == 'junior'"),
                "Solo los juniors ven los proyectos evaluados")
    }

    @Test("Hay índices para cada campo que se consulta")
    func projectIndexes() throws {
        let indexes = try #require(try projectsNode()[".indexOn"] as? [String])
        #expect(Set(indexes) == [
            ProjectQueries.clientIdField, ProjectQueries.statusField,
            ProjectQueries.mentorIdField, ProjectQueries.juniorIdField
        ])
    }

    @Test("Los límites de proyecto e hitos son los mismos que valida la app")
    func projectLimitsMatchValidator() throws {
        #expect(try projectRule(at: ["title"]).contains("length <= \(ProjectLimits.maximumTitleLength)"))
        #expect(try projectRule(at: ["description"]).contains("length <= \(ProjectLimits.maximumDescriptionLength)"))
        #expect(try projectRule(at: ["clientName"]).contains("length <= \(FieldValidators.maximumNameLength)"))
        #expect(try projectRule(at: ["mentorName"]).contains("length <= \(FieldValidators.maximumNameLength)"))

        // Stack: solo ids del banco, contados con el ternario, de 1 al máximo y con al menos uno iOS.
        let techStack = try #require(try projectsNode()["$projectId"] as? [String: Any])["techStack"] as? [String: Any]
        let stackKeys = Set(try #require(techStack).keys.filter { !$0.hasPrefix("$") && !$0.hasPrefix(".") })
        #expect(stackKeys == Set(TechnologyBank.all.map(\.id)), "La regla del stack debe tener exactamente los ids del banco")
        #expect(techStack?["$other"] != nil)
        let stackRule = try projectRule(at: ["techStack"])
        #expect(stackRule.contains(") >= 1 && ("))
        #expect(stackRule.contains(") <= \(ProjectLimits.maximumTechnologies)"))
        for id in TechnologyBank.iosIDs {
            #expect(stackRule.contains("newData.hasChild('\(id)') ||") || stackRule.contains("newData.hasChild('\(id)'))"),
                    "Falta la tecnología iOS \(id) en la exigencia iOS")
        }
        #expect(try projectRule(at: ["techStack", "swift"]).contains("newData.val() == true"))
        #expect(try projectRule(at: ["company"]).contains("length <= \(FieldValidators.maximumCompanyLength)"))

        let amount = try projectRule(at: ["milestones", "m1", "amount"])
        #expect(amount.contains(">= \(ProjectLimits.minimumAmount)"))
        #expect(amount.contains("<= \(ProjectLimits.maximumAmount)"))
        #expect(amount.contains("% 1 == 0"), "El monto debe ser un entero")
        #expect(try projectRule(at: ["milestones", "m1", "title"]).contains("length <= \(ProjectLimits.maximumMilestoneTitleLength)"))
        #expect(try projectRule(at: ["milestones", "m1", "description"]).contains("length <= \(ProjectLimits.maximumMilestoneDescriptionLength)"))
    }

    @Test("Los hitos son m1…m5, sin huecos y sin claves extra")
    func milestoneKeysInRules() throws {
        let milestones = try #require(try projectsNode()["$projectId"] as? [String: Any])["milestones"] as? [String: Any]
        let keys = try #require(milestones).keys.filter { $0.hasPrefix("m") }
        #expect(Set(keys) == Set((1...ProjectLimits.maximumMilestones).map { "m\($0)" }))
        #expect(milestones?["$other"] != nil)
        for number in 2...ProjectLimits.maximumMilestones {
            #expect(try projectRule(at: ["milestones", "m\(number)"]).contains("newData.parent().hasChild('m\(number - 1)')"))
        }
    }

    @Test("Crear lo hace el cliente dueño; evaluar, un mentor; tomar, un junior; nadie borra")
    func projectWriteRule() throws {
        let write = try projectRule(at: [], key: ".write")
        #expect(write.contains("newData.exists()"))
        #expect(write.contains("'/role').val() == 'client' && newData.child('clientId').val() == auth.uid"))
        #expect(write.contains("data.child('status').val() == 'open' && root.child('users/' + auth.uid + '/role').val() == 'mentor'"
                               + " && newData.child('status').val() == 'evaluated' && newData.child('mentorId').val() == auth.uid"))
        #expect(write.contains("data.child('status').val() == 'evaluated' && root.child('users/' + auth.uid + '/role').val() == 'junior'"
                               + " && newData.child('status').val() == 'inProgress' && newData.child('juniorId').val() == auth.uid"))

        let status = try projectRule(at: ["status"])
        #expect(status.contains("(data.val() == 'open' && newData.val() == 'evaluated')"))
        #expect(status.contains("(data.val() == 'evaluated' && newData.val() == 'inProgress')"))
    }

    @Test("Los datos del proyecto no cambian después de escribirlos", arguments: [
        "clientId", "clientName", "company", "title", "description", "mentorId", "mentorName", "juniorId", "juniorName"
    ])
    func immutableProjectFields(field: String) throws {
        #expect(try projectRule(at: [field]).contains("newData.val() == data.val()"))
    }
}
