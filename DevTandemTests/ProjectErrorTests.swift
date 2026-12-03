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

    @Test("El permiso denegado se traduce según la operación: postular, elegir, proponer o aceptar")
    func takingPermissionDenied() {
        // Postulaciones y elección del junior.
        #expect(ProjectError.fromApplying(.permissionDenied) == .notAvailableForApplications)
        #expect(ProjectError.fromApplying(.network) == .network)
        #expect(ProjectError.fromSelecting(.permissionDenied) == .juniorAlreadyChosen)
        #expect(ProjectError.fromSelecting(.timeout) == .timeout)

        // Propuestas: el permiso denegado depende de si la propuesta ya fue aceptada.
        #expect(ProjectError.fromProposalWrite(.permissionDenied, isAccepted: false) == .notOpenAnymore)
        #expect(ProjectError.fromProposalWrite(.permissionDenied, isAccepted: true) == .proposalBinding)
        #expect(ProjectError.fromProposalWrite(.network, isAccepted: true) == .network)
        #expect(ProjectError.fromAccepting(.permissionDenied) == .proposalChanged)
        #expect(ProjectError.fromAccepting(.timeout) == .timeout)
    }

    @Test("Todos los errores tienen mensaje en español sin datos técnicos de Firebase", arguments: [
        ProjectError.network, .timeout, .permissionDenied, .notAvailableForApplications, .juniorAlreadyChosen,
        .profileNeedsUpdate, .notOpenAnymore, .proposalBinding,
        .proposalChanged, .sessionMissing, .unexpected(code: 3)
    ])
    func messages(error: ProjectError) throws {
        let message = try #require(error.errorDescription)
        #expect(!message.isEmpty)
        #expect(!message.contains("Firebase"))
        #expect(!message.contains("permission_denied"))
    }
}

struct ProjectQueriesTests {

    @Test("El cliente consulta por su uid en clientId, con límite")
    func clientQuery() {
        #expect(ProjectQueries.client(uid: "uid-1") == ProjectQuery(orderByChild: "clientId", equalTo: "uid-1", limitToFirst: 50))
    }

    @Test("Mentor y junior consultan por estado (open y evaluated) con un máximo de 50")
    func openQuery() {
        #expect(ProjectQueries.mentorOpen == ProjectQuery(orderByChild: "status", equalTo: "open", limitToFirst: 50))
        #expect(ProjectQueries.juniorAvailable == ProjectQuery(orderByChild: "status", equalTo: "evaluated", limitToFirst: 50))
    }

    @Test("Mentor y junior consultan sus proyectos por mentorId y juniorId")
    func juniorQuery() {
        #expect(ProjectQueries.mentor(uid: "uid-3") == ProjectQuery(orderByChild: "mentorId", equalTo: "uid-3", limitToFirst: 50))
        #expect(ProjectQueries.junior(uid: "uid-2") == ProjectQuery(orderByChild: "juniorId", equalTo: "uid-2", limitToFirst: 50))
    }

    @Test("Los campos de las consultas son claves del contrato de ProjectRecord")
    func fieldsMatchContract() {
        #expect(ProjectQueries.clientIdField == ProjectRecord.CodingKeys.clientId.rawValue)
        #expect(ProjectQueries.statusField == ProjectRecord.CodingKeys.status.rawValue)
        #expect(ProjectQueries.mentorIdField == ProjectRecord.CodingKeys.mentorId.rawValue)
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
