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

    init(projects: [Project] = []) {
        self.projects = projects
    }

    func create(_ record: ProjectRecord) async throws(RemoteDataError) -> String {
        "proyecto-vista-previa"
    }

    func projects(matching query: ProjectQuery) -> AsyncStream<ProjectListEvent> {
        let projects = projects
        return AsyncStream { continuation in
            continuation.yield(.loaded(projects))
        }
    }

    func evaluate(projectId: String, mentorId: String, mentorName: String, techStack: [String]) async throws(RemoteDataError) {}

    func take(projectId: String, juniorId: String, juniorName: String) async throws(RemoteDataError) {}
}

extension Project {
    /// Proyectos ficticios para los #Preview.
    static let previewProjects: [Project] = [
        Project(id: "vista-1", record: ProjectRecord(
            clientId: "uid-vista-previa",
            clientName: "Rosa Quispe Huamán",
            company: "Panadería Santa Rosita",
            title: "Tienda en línea de panes y postres",
            description: "Catálogo con fotos, carrito y pedidos para recoger en tienda.",
            status: .inProgress,
            createdAt: Date(timeIntervalSince1970: 1_790_000_000),
            mentorId: "uid-mentor",
            mentorName: "Carmen Rojas",
            techStack: ["swift", "swiftui", "firebase"],
            juniorId: "uid-junior",
            juniorName: "Diego Mamani",
            takenAt: Date(timeIntervalSince1970: 1_790_100_000),
            milestones: [
                Milestone(title: "Catálogo de productos", description: "", amount: 600, status: .released),
                Milestone(title: "Carrito y pedidos", description: "Con resumen del pedido.", amount: 900, status: .inReview),
                Milestone(title: "Panel de administración", description: "", amount: 700, status: .funded)
            ]
        )),
        Project(id: "vista-2", record: ProjectRecord(
            clientId: "uid-vista-previa",
            clientName: "Rosa Quispe Huamán",
            company: "Panadería Santa Rosita",
            title: "Página de reservas para cumpleaños",
            description: "Formulario de reservas con confirmación por correo.",
            status: .open,
            createdAt: Date(timeIntervalSince1970: 1_790_200_000),
            milestones: [
                Milestone(title: "Diseño y maqueta", description: "", amount: 350, status: .funded),
                Milestone(title: "Formulario de reservas", description: "", amount: 450, status: .funded)
            ]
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
