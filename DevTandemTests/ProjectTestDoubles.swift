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

    func proposals(forProject projectId: String) -> AsyncStream<LiveEvent<[Proposal]>> {
        AsyncStream { $0.finish() }
    }

    func proposal(forProject projectId: String, mentorId: String) -> AsyncStream<LiveEvent<Proposal?>> {
        AsyncStream { $0.finish() }
    }

    func submitProposal(_ record: ProposalRecord, projectId: String, mentorId: String, isNew: Bool) async throws(RemoteDataError) {}

    func withdrawProposal(projectId: String, mentorId: String) async throws(RemoteDataError) {}

    func acceptProposal(_ proposal: Proposal) async throws(RemoteDataError) {}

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
        milestones: [Milestone] = [Milestone(title: "Hito", complexity: .medium, estimatedDays: 5, amount: 100, escrowStatus: .funded)]
    ) -> Project {
        let hasMentor = status.requiresMentor
        return Project(id: id, record: ProjectRecord(
            clientId: "uid-cliente",
            clientName: "Rosa Quispe",
            company: "Panadería Santa Rosita",
            title: "Proyecto \(id)",
            description: "Descripción",
            referenceBudget: 1_000,
            status: status,
            createdAt: Date(timeIntervalSince1970: createdAt),
            mentorId: hasMentor ? "uid-mentor" : nil,
            mentorName: hasMentor ? "Carmen Rojas" : nil,
            techStack: hasMentor ? techStack : [],
            price: hasMentor ? milestones.reduce(0) { $0 + $1.amount } : nil,
            milestones: hasMentor ? milestones : [],
            juniorId: status.requiresJunior ? "uid-junior" : nil,
            juniorName: status.requiresJunior ? "Diego Mamani" : nil,
            takenAt: status.requiresJunior ? Date(timeIntervalSince1970: createdAt + 60) : nil
        ))
    }
}
