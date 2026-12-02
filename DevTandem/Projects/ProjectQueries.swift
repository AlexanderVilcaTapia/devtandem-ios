//
//  ProjectQueries.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 24/11/26.
//

import Foundation

/// Parámetros de una consulta a `/projects`. Las reglas de lectura exigen exactamente estos
/// parámetros (reglas basadas en consultas): una consulta distinta falla con permission_denied.
nonisolated struct ProjectQuery: Equatable, Hashable, Sendable {
    let orderByChild: String
    let equalTo: String
    let limitToFirst: Int?
}

/// Las únicas consultas que hace la app: una por rol y por lista, todas con índice y con límite.
/// `DatabaseRulesTests` comprueba que la regla de `/projects` las permita con los mismos campos,
/// valores y límite.
nonisolated enum ProjectQueries {
    static let path = "projects"
    static let clientIdField = "clientId"
    static let statusField = "status"
    static let mentorIdField = "mentorId"
    static let juniorIdField = "juniorId"
    /// Máximo de proyectos que se piden en cada lista (sin paginación en esta versión).
    static let maximumResults = 50

    /// Cliente: sus proyectos.
    static func client(uid: String) -> ProjectQuery {
        ProjectQuery(orderByChild: clientIdField, equalTo: uid, limitToFirst: maximumResults)
    }

    /// Mentor: proyectos publicados que esperan evaluación. Solo los mentores pueden pedirlos.
    static let mentorOpen = ProjectQuery(
        orderByChild: statusField,
        equalTo: ProjectStatus.open.rawValue,
        limitToFirst: maximumResults
    )

    /// Mentor: proyectos que evaluó.
    static func mentor(uid: String) -> ProjectQuery {
        ProjectQuery(orderByChild: mentorIdField, equalTo: uid, limitToFirst: maximumResults)
    }

    /// Junior: proyectos evaluados que esperan junior. Solo los juniors pueden pedirlos.
    static let juniorAvailable = ProjectQuery(
        orderByChild: statusField,
        equalTo: ProjectStatus.evaluated.rawValue,
        limitToFirst: maximumResults
    )

    /// Junior: proyectos que tomó.
    static func junior(uid: String) -> ProjectQuery {
        ProjectQuery(orderByChild: juniorIdField, equalTo: uid, limitToFirst: maximumResults)
    }
}
