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
    var evaluateError: RemoteDataError?
    private(set) var evaluations: [(projectId: String, mentorId: String, mentorName: String, techStack: [String])] = []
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

    func evaluate(projectId: String, mentorId: String, mentorName: String, techStack: [String]) async throws(RemoteDataError) {
        evaluations.append((projectId, mentorId, mentorName, techStack))
        if let evaluateError { throw evaluateError }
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
        techStack: [String] = ["swift"],
        createdAt: TimeInterval = 1_700_000_000,
        milestones: [Milestone] = [Milestone(title: "Hito", description: "", amount: 100, status: .funded)]
    ) -> Project {
        Project(id: id, record: ProjectRecord(
            clientId: "uid-cliente",
            clientName: "Rosa Quispe",
            company: "Panadería Santa Rosita",
            title: "Proyecto \(id)",
            description: "Descripción",
            status: status,
            createdAt: Date(timeIntervalSince1970: createdAt),
            mentorId: status == .open ? nil : "uid-mentor",
            mentorName: status == .open ? nil : "Carmen Rojas",
            techStack: status == .open ? [] : techStack,
            juniorId: status.requiresJunior ? "uid-junior" : nil,
            juniorName: status.requiresJunior ? "Diego Mamani" : nil,
            takenAt: status.requiresJunior ? Date(timeIntervalSince1970: createdAt + 60) : nil,
            milestones: milestones
        ))
    }
}
