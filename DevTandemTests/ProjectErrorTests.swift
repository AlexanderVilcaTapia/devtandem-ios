//
//  ProjectErrorTests.swift
//  DevTandemTests
//
//  Created by Alexander Manuel Vilca Tapia on 24/11/26.
//

import Foundation
import Testing
@testable import DevTandem

struct ProjectErrorTests {

    @Test("Errores de lectura y creación se traducen sin perder el motivo", arguments: [
        (RemoteDataError.network, ProjectError.network),
        (RemoteDataError.timeout, ProjectError.timeout),
        (RemoteDataError.permissionDenied, ProjectError.permissionDenied),
        (RemoteDataError.unexpected(code: 7), ProjectError.unexpected(code: 7))
    ])
    func fromRemote(remote: RemoteDataError, expected: ProjectError) {
        #expect(ProjectError.from(remote) == expected)
    }

    @Test("Al tomar un proyecto, el permiso denegado significa que ya no está disponible")
    func takingPermissionDenied() {
        #expect(ProjectError.fromTaking(.permissionDenied) == .projectUnavailable)
        #expect(ProjectError.fromTaking(.network) == .network)
        #expect(ProjectError.fromTaking(.timeout) == .timeout)
    }

    @Test("Todos los errores tienen mensaje en español sin datos técnicos de Firebase", arguments: [
        ProjectError.network, .timeout, .permissionDenied, .projectUnavailable, .sessionMissing, .unexpected(code: 3)
    ])
    func messages(error: ProjectError) throws {
        let message = try #require(error.errorDescription)
        #expect(!message.isEmpty)
        #expect(!message.contains("Firebase"))
        #expect(!message.contains("permission_denied"))
    }
}

struct ProjectQueriesTests {

    @Test("El cliente consulta por su uid en clientId, sin límite")
    func clientQuery() {
        #expect(ProjectQueries.client(uid: "uid-1") == ProjectQuery(orderByChild: "clientId", equalTo: "uid-1", limitToFirst: nil))
    }

    @Test("Los disponibles se consultan por estado abierto con un máximo de 50")
    func openQuery() {
        #expect(ProjectQueries.open == ProjectQuery(orderByChild: "status", equalTo: "open", limitToFirst: 50))
    }

    @Test("El junior consulta sus proyectos por juniorId")
    func juniorQuery() {
        #expect(ProjectQueries.junior(uid: "uid-2") == ProjectQuery(orderByChild: "juniorId", equalTo: "uid-2", limitToFirst: nil))
    }

    @Test("Los campos de las consultas son claves del contrato de ProjectRecord")
    func fieldsMatchContract() {
        #expect(ProjectQueries.clientIdField == ProjectRecord.CodingKeys.clientId.rawValue)
        #expect(ProjectQueries.statusField == ProjectRecord.CodingKeys.status.rawValue)
        #expect(ProjectQueries.juniorIdField == ProjectRecord.CodingKeys.juniorId.rawValue)
    }
}

@MainActor
struct AccountServiceCurrentUserTests {

    @Test("currentUserID delega en AuthService")
    func currentUserID() {
        let log = CallLog()
        let auth = FakeAuthService(log: log)
        let service = AccountService(auth: auth, profiles: FakeProfileRepository(log: log))

        #expect(service.currentUserID == nil)
        auth.restoredUserResult = AuthUser(uid: "uid-ana", email: nil)
        #expect(service.currentUserID == "uid-ana")
    }
}
