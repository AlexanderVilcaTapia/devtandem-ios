//
//  ProjectQueries.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 24/11/26.
//

import Foundation

/// Parámetros de una consulta a `/projects`. Las reglas de lectura exigen exactamente estos
/// parámetros (reglas basadas en consultas): una consulta distinta falla con permission_denied.
nonisolated struct ProjectQuery: Equatable, Sendable {
    let orderByChild: String
    let equalTo: String
    let limitToFirst: Int?
}

/// Las únicas consultas que hace la app. `DatabaseRulesTests` comprueba que la regla de `/projects`
/// las permita con los mismos campos, valores y límite.
nonisolated enum ProjectQueries {
    static let path = "projects"
    static let clientIdField = "clientId"
    static let statusField = "status"
    static let juniorIdField = "juniorId"
    /// Máximo de proyectos disponibles que se piden (sin paginación en esta versión).
    static let maximumOpenProjects = 50

    /// Proyectos del cliente con sesión abierta.
    static func client(uid: String) -> ProjectQuery {
        ProjectQuery(orderByChild: clientIdField, equalTo: uid, limitToFirst: nil)
    }

    /// Proyectos que esperan junior. Solo los juniors pueden pedirlos.
    static let open = ProjectQuery(
        orderByChild: statusField,
        equalTo: ProjectStatus.open.rawValue,
        limitToFirst: maximumOpenProjects
    )

    /// Proyectos tomados por el junior con sesión abierta.
    static func junior(uid: String) -> ProjectQuery {
        ProjectQuery(orderByChild: juniorIdField, equalTo: uid, limitToFirst: nil)
    }
}
