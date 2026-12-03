//
//  PreviewProfiles.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 24/11/26.
//

#if DEBUG
import Foundation

/// Perfiles ficticios para los #Preview de Xcode. Solo existen en compilaciones de depuración.
extension UserProfile {
    static let previewClient = UserProfile(
        name: "Rosa Quispe Huamán",
        email: "rosa@ejemplo.com",
        createdAt: Date(timeIntervalSince1970: 1_790_000_000),
        details: .client(ClientProfile(
            company: "Panadería Santa Rosita",
            industry: .food,
            projectType: .ecommerce,
            companySize: .micro
        ))
    )

    static let previewJunior = UserProfile(
        name: "Diego Mamani",
        email: "diego@ejemplo.com",
        createdAt: Date(timeIntervalSince1970: 1_790_000_000),
        details: .junior(JuniorProfile(
            experience: .lessThanOneYear,
            technologies: ["Swift", "SwiftUI", "Firebase", "Git"],
            githubURL: "https://github.com/diego-ejemplo",
            availability: .tenToTwentyHours
        ))
    )

    static let previewMentor = UserProfile(
        name: "Lucía Paredes",
        email: "lucia@ejemplo.com",
        createdAt: Date(timeIntervalSince1970: 1_790_000_000),
        details: .mentor(MentorProfile(
            experience: .moreThanEightYears,
            technologies: ["Swift", "Kotlin", "Node.js", "PostgreSQL"],
            githubURL: "https://github.com/lucia-ejemplo",
            inviteCode: "EJEMPLO",
            availability: .fiveToTenHours
        ))
    )
}

/// Servicio de autenticación que no toca Firebase, para que los #Preview no dependan de la red
/// ni de `FirebaseApp.configure()`. Cerrar sesión siempre funciona; lo demás falla.
final class PreviewAuthService: AuthService {
    var currentUserID: String? { "uid-vista-previa" }

    func restoredUser() async -> AuthUser? { nil }

    func createAccount(email: String, password: String) async throws(AccountError) -> AuthUser {
        throw .unexpected(code: -1)
    }

    func signIn(email: String, password: String) async throws(AccountError) -> AuthUser {
        throw .unexpected(code: -1)
    }

    func sendPasswordReset(email: String) async throws(AccountError) {}

    func deleteCurrentUser() async throws(AccountError) {}

    func signOut() throws(AccountError) {}
}

/// Repositorio de perfiles sin Firebase, para los #Preview.
final class PreviewProfileRepository: ProfileRepository {
    func save(_ profile: UserProfile, uid: String) async throws(RemoteDataError) {}

    func fetchProfile(uid: String) async throws(RemoteDataError) -> UserProfile {
        throw .notFound
    }

    func update(_ profile: UserProfile, uid: String) async throws(RemoteDataError) {}

    func discardPendingWrites() {}
}

/// Repositorio de proyectos sin Firebase, para los #Preview: lista fija y escrituras que siempre funcionan.
final class PreviewProjectRepository: ProjectRepository {
    private let projects: [Project]
    /// Si es true, cada consulta devuelve solo los proyectos que le corresponden: por estado, o los que
    /// tienen senior (consulta por `mentorId`) o junior (por `juniorId`), como si el usuario de la vista
    /// previa fuera ese senior o ese junior. Si es false, toda consulta devuelve la lista completa.
    private let filtersByQuery: Bool
    /// Proyectos donde el usuario de la vista previa ya envió su propuesta o su postulación.
    private let ownEntryProjectIDs: Set<String>

    init(projects: [Project] = [], filtersByQuery: Bool = false, ownEntryProjectIDs: Set<String> = []) {
        self.projects = projects
        self.filtersByQuery = filtersByQuery
        self.ownEntryProjectIDs = ownEntryProjectIDs
    }

    private func matches(_ project: Project, _ query: ProjectQuery) -> Bool {
        guard filtersByQuery else { return true }
        switch query.orderByChild {
        case ProjectQueries.statusField: return project.status.rawValue == query.equalTo
        case ProjectQueries.mentorIdField: return project.mentorId != nil
        case ProjectQueries.juniorIdField: return project.juniorId != nil
        default: return true
        }
    }

    func create(_ record: ProjectRecord) async throws(RemoteDataError) -> String {
        "proyecto-vista-previa"
    }

    func projects(matching query: ProjectQuery) -> AsyncStream<ProjectListEvent> {
        let projects = projects.filter { matches($0, query) }
        return AsyncStream { continuation in
            continuation.yield(.loaded(projects))
        }
    }

    func project(id: String) -> AsyncStream<LiveEvent<ProjectNode>> {
        let node = projects.first { $0.id == id }.map(ProjectNode.found) ?? .missing
        return AsyncStream { continuation in
            continuation.yield(.loaded(node))
        }
    }

    func applications(forProject projectId: String) -> AsyncStream<LiveEvent<[Application]>> {
        let applications = Application.previewApplications(projectId: projectId)
        return AsyncStream { continuation in
            continuation.yield(.loaded(applications))
        }
    }

    func application(forProject projectId: String, juniorId: String) -> AsyncStream<LiveEvent<Application?>> {
        let application = ownEntryProjectIDs.contains(projectId)
            ? Application.previewApplications(projectId: projectId).first
            : nil
        return AsyncStream { continuation in
            continuation.yield(.loaded(application))
        }
    }

    func apply(_ record: ApplicationRecord, projectId: String, juniorId: String) async throws(RemoteDataError) {}

    func withdrawApplication(projectId: String, juniorId: String) async throws(RemoteDataError) {}

    func selectJunior(_ application: Application) async throws(RemoteDataError) {}

    func proposals(forProject projectId: String) -> AsyncStream<LiveEvent<[Proposal]>> {
        let proposals = Proposal.previewProposals(projectId: projectId)
        return AsyncStream { continuation in
            continuation.yield(.loaded(proposals))
        }
    }

    func proposal(forProject projectId: String, mentorId: String) -> AsyncStream<LiveEvent<Proposal?>> {
        let proposal = ownEntryProjectIDs.contains(projectId)
            ? Proposal.previewProposals(projectId: projectId).first
            : nil
        return AsyncStream { continuation in
            continuation.yield(.loaded(proposal))
        }
    }

    func submitProposal(_ record: ProposalRecord, projectId: String, mentorId: String, isNew: Bool) async throws(RemoteDataError) {}

    func withdrawProposal(projectId: String, mentorId: String) async throws(RemoteDataError) {}

    func acceptProposal(_ proposal: Proposal) async throws(RemoteDataError) {}
}

extension Application {
    /// Postulaciones ficticias para los #Preview.
    static func previewApplications(projectId: String) -> [Application] {
        [
            Application(projectId: projectId, juniorId: "uid-junior-1", record: ApplicationRecord(
                juniorName: "Diego Mamani",
                message: "Ya hice una app con SwiftUI y Firebase para mi instituto.",
                snapshot: ApplicationSnapshot(technologies: ["swift", "swiftui", "firebase", "git"], experience: .lessThanOneYear, github: "https://github.com/octocat"),
                createdAt: Date(timeIntervalSince1970: 1_790_400_000)
            )),
            Application(projectId: projectId, juniorId: "uid-junior-2", record: ApplicationRecord(
                juniorName: "Ana Torres",
                message: nil,
                snapshot: ApplicationSnapshot(technologies: ["kotlin", "swift"], experience: .noExperience, github: "https://github.com/ana-ejemplo"),
                createdAt: Date(timeIntervalSince1970: 1_790_410_000)
            ))
        ]
    }
}

extension Proposal {
    /// Propuestas ficticias para los #Preview, de la más barata a la más cara.
    static func previewProposals(projectId: String) -> [Proposal] {
        [
            Proposal(projectId: projectId, mentorId: "uid-mentor-1", record: ProposalRecord(
                mentorName: "Carmen Rojas",
                message: "Lo resuelvo con SwiftUI y Firebase; el junior empieza por el formulario.",
                techStack: ["swift", "swiftui", "firebase"],
                milestones: [
                    MilestonePlan(title: "Diseño y formulario", complexity: .low, estimatedDays: 5, amount: 300),
                    MilestonePlan(title: "Confirmación por correo", complexity: .medium, estimatedDays: 6, amount: 400)
                ],
                createdAt: Date(timeIntervalSince1970: 1_790_300_000),
                updatedAt: Date(timeIntervalSince1970: 1_790_300_000)
            )),
            Proposal(projectId: projectId, mentorId: "uid-mentor-2", record: ProposalRecord(
                mentorName: "Lucía Paredes",
                message: "Propongo UIKit con un backend en Node.js para las reservas.",
                techStack: ["swift", "uikit", "nodejs"],
                milestones: [
                    MilestonePlan(title: "Maqueta", complexity: .low, estimatedDays: 4, amount: 250),
                    MilestonePlan(title: "API de reservas", complexity: .high, estimatedDays: 10, amount: 500),
                    MilestonePlan(title: "Pruebas y publicación", complexity: .medium, estimatedDays: 4, amount: 200)
                ],
                createdAt: Date(timeIntervalSince1970: 1_790_310_000),
                updatedAt: Date(timeIntervalSince1970: 1_790_310_000)
            ))
        ].sorted { $0.price < $1.price }
    }
}

extension Project {
    /// Hitos ficticios de una propuesta aceptada, para los #Preview.
    static let previewPlans: [MilestonePlan] = [
        MilestonePlan(title: "Catálogo de productos", complexity: .medium, estimatedDays: 10, amount: 600),
        MilestonePlan(title: "Carrito y pedidos", complexity: .high, estimatedDays: 14, amount: 900),
        MilestonePlan(title: "Panel de administración", complexity: .low, estimatedDays: 7, amount: 700)
    ]

    /// Proyectos ficticios para los #Preview: uno en curso, uno con senior asignado y uno abierto.
    static let previewProjects: [Project] = [
        Project(id: "vista-1", record: ProjectRecord(
            clientId: "uid-vista-previa",
            clientName: "Rosa Quispe Huamán",
            company: "Panadería Santa Rosita",
            title: "Tienda en línea de panes y postres",
            description: "Catálogo con fotos, carrito y pedidos para recoger en tienda.",
            referenceBudget: 2_500,
            status: .inProgress,
            createdAt: Date(timeIntervalSince1970: 1_790_000_000),
            mentorId: "uid-mentor",
            mentorName: "Carmen Rojas",
            techStack: ["swift", "swiftui", "firebase"],
            price: 2_200,
            milestones: previewPlans.map { Milestone(plan: $0) },
            juniorId: "uid-junior",
            juniorName: "Diego Mamani",
            takenAt: Date(timeIntervalSince1970: 1_790_100_000)
        )),
        Project(id: "vista-2", record: ProjectRecord(
            clientId: "uid-vista-previa",
            clientName: "Rosa Quispe Huamán",
            company: "Panadería Santa Rosita",
            title: "App de fidelización con puntos",
            description: "Los clientes juntan puntos por compra y los canjean por postres.",
            referenceBudget: 1_800,
            status: .evaluated,
            createdAt: Date(timeIntervalSince1970: 1_790_150_000),
            mentorId: "uid-mentor",
            mentorName: "Carmen Rojas",
            techStack: ["swift", "swiftui", "firebase"],
            price: 1_500,
            milestones: [
                Milestone(plan: MilestonePlan(title: "Registro y puntos", complexity: .medium, estimatedDays: 8, amount: 800)),
                Milestone(plan: MilestonePlan(title: "Canje de premios", complexity: .low, estimatedDays: 6, amount: 700))
            ]
        )),
        Project(id: "vista-3", record: ProjectRecord(
            clientId: "uid-vista-previa",
            clientName: "Rosa Quispe Huamán",
            company: "Panadería Santa Rosita",
            title: "Página de reservas para cumpleaños",
            description: "Formulario de reservas con confirmación por correo.",
            referenceBudget: 800,
            status: .open,
            createdAt: Date(timeIntervalSince1970: 1_790_200_000)
        ))
    ]
}

extension AccountService {
    /// `AccountService` para los #Preview: no usa Firebase.
    static func preview() -> AccountService {
        AccountService(auth: PreviewAuthService(), profiles: PreviewProfileRepository())
    }
}
#endif
