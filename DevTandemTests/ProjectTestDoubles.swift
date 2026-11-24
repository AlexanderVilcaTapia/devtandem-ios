//
//  ProjectTestDoubles.swift
//  DevTandemTests
//
//  Created by Alexander Manuel Vilca Tapia on 24/11/26.
//

import Foundation
@testable import DevTandem

/// Repositorio de proyectos falso: registra llamadas y permite emitir eventos de listas a mano.
@MainActor
final class FakeProjectRepository: ProjectRepository {
    var createResult: Result<String, RemoteDataError> = .success("proyecto-nuevo")
    var takeError: RemoteDataError?
    private(set) var createdRecords: [ProjectRecord] = []
    private(set) var takes: [(projectId: String, juniorId: String, juniorName: String)] = []
    private(set) var requestedQueries: [ProjectQuery] = []
    private var continuations: [AsyncStream<ProjectListEvent>.Continuation] = []

    func create(_ record: ProjectRecord) async throws(RemoteDataError) -> String {
        createdRecords.append(record)
        switch createResult {
        case .success(let id): return id
        case .failure(let error): throw error
        }
    }

    func projects(matching query: ProjectQuery) -> AsyncStream<ProjectListEvent> {
        requestedQueries.append(query)
        let (stream, continuation) = AsyncStream<ProjectListEvent>.makeStream()
        continuations.append(continuation)
        return stream
    }

    func take(projectId: String, juniorId: String, juniorName: String) async throws(RemoteDataError) {
        takes.append((projectId, juniorId, juniorName))
        if let takeError { throw takeError }
    }

    /// Emite un evento en el último stream pedido.
    func emit(_ event: ProjectListEvent) {
        continuations.last?.yield(event)
    }

    /// Termina el último stream pedido (como cuando Firebase cancela el listener).
    func finishLast() {
        continuations.last?.finish()
    }
}

/// Datos de proyectos para las pruebas.
enum ProjectFixtures {
    static func project(
        id: String = "p1",
        status: ProjectStatus = .open,
        technologies: [String] = ["Swift"],
        createdAt: TimeInterval = 1_700_000_000,
        milestones: [Milestone] = [Milestone(title: "Hito", description: "", amount: 100, status: .funded)]
    ) -> Project {
        Project(id: id, record: ProjectRecord(
            clientId: "uid-cliente",
            clientName: "Rosa Quispe",
            company: "Panadería Santa Rosita",
            title: "Proyecto \(id)",
            description: "Descripción",
            technologies: technologies,
            status: status,
            createdAt: Date(timeIntervalSince1970: createdAt),
            juniorId: status == .open ? nil : "uid-junior",
            juniorName: status == .open ? nil : "Diego Mamani",
            takenAt: status == .open ? nil : Date(timeIntervalSince1970: createdAt + 60),
            milestones: milestones
        ))
    }
}
