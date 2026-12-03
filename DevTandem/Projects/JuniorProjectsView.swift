//
//  JuniorProjectsView.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 2/12/26.
//

import SwiftUI

/// Pestaña "Proyectos" del junior: tabla UIKit con los proyectos con senior asignado ("Para ti", con un
/// badge de coincidencias con su perfil) y aquellos en los que el senior lo eligió ("Mis proyectos").
struct JuniorProjectsView: View {
    @State private var available: ProjectListViewModel
    @State private var mine: ProjectListViewModel
    @State private var selectedProjectID: String?
    /// Proyecto tal como estaba al abrirlo. Desde ahí el detalle lo sigue en vivo por su cuenta,
    /// aunque pase de "Para ti" a "Mis proyectos" o salga de la lista.
    @State private var openedProject: Project?

    private let repository: ProjectRepository
    private let accountService: AccountService
    private let juniorName: String
    private let junior: JuniorProfile

    private static let availableSection = "available"
    private static let mineSection = "mine"

    init(repository: ProjectRepository, accountService: AccountService, juniorName: String, junior: JuniorProfile) {
        self.repository = repository
        self.accountService = accountService
        self.juniorName = juniorName
        self.junior = junior
        _available = State(initialValue: ProjectListViewModel(repository: repository, query: ProjectQueries.juniorAvailable))
        _mine = State(initialValue: ProjectListViewModel(
            repository: repository,
            query: ProjectQueries.junior(uid: accountService.currentUserID ?? "")
        ))
    }

    private var sections: [ProjectTableSection] {
        [
            ProjectTableSection(
                id: Self.availableSection,
                title: "Para ti, con senior asignado",
                state: available.state,
                emptyMessage: "No hay proyectos esperando junior por ahora. Vuelve más tarde."
            ) { project in
                let matches = project.record.sharedTechnologies(with: junior.technologies).count
                return ProjectTableRow(
                    projectID: project.id,
                    title: project.title,
                    subtitle: project.summaryLine,
                    detail: project.techStackLine,
                    badge: Self.matchesText(matches),
                    badgeStyle: matches > 0 ? .positive : .warning
                )
            },
            ProjectTableSection(
                id: Self.mineSection,
                title: "Mis proyectos",
                state: mine.state,
                emptyMessage: "Aún no te eligieron en ningún proyecto. Postula a los de «Para ti»."
            ) { project in
                ProjectTableRow(
                    projectID: project.id,
                    title: project.title,
                    subtitle: project.summaryLine,
                    detail: project.mentorName.map { "Senior: \($0)" },
                    badge: project.status.title,
                    badgeStyle: .positive
                )
            }
        ]
    }

    static func matchesText(_ count: Int) -> String {
        switch count {
        case 0: return "Sin coincidencias"
        case 1: return "1 coincidencia"
        default: return "\(count) coincidencias"
        }
    }

    var body: some View {
        Group {
            if accountService.currentUserID == nil {
                ContentUnavailableView(
                    "Tu sesión no está activa",
                    systemImage: "person.crop.circle.badge.exclamationmark",
                    description: Text(ProjectError.sessionMissing.errorDescription ?? "")
                )
            } else {
                ProjectTableView(sections: sections) { id in
                    openedProject = (available.projects + mine.projects).first { $0.id == id }
                    selectedProjectID = id
                } onRetry: { sectionID in
                    sectionID == Self.availableSection ? available.retry() : mine.retry()
                }
                .ignoresSafeArea(edges: .bottom)
            }
        }
        .navigationTitle("Proyectos")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: available.reloadToken) { await available.load() }
        .task(id: mine.reloadToken) { await mine.load() }
        .navigationDestination(item: $selectedProjectID) { id in
            if let project = openedProject, project.id == id {
                JuniorProjectDetailScreen(
                    project: project,
                    repository: repository,
                    accountService: accountService,
                    juniorName: juniorName,
                    junior: junior
                )
                .id(id)
            } else {
                ContentUnavailableView(
                    "Este proyecto ya no está disponible",
                    systemImage: "tray",
                    description: Text("El senior pudo haber elegido a otro junior.")
                )
            }
        }
    }
}

/// Detalle del proyecto para el junior: coincidencias con su perfil, "Postular" y, si ya postuló,
/// "Retirar postulación" mientras el senior no elija.
private struct JuniorProjectDetailScreen: View {
    /// El proyecto en vivo: un solo listener que comparte con la postulación.
    @State private var liveProject: LiveProjectViewModel
    @State private var viewModel: ApplyViewModel

    init(project: Project, repository: ProjectRepository, accountService: AccountService, juniorName: String, junior: JuniorProfile) {
        let liveProject = LiveProjectViewModel(
            project: project,
            repository: repository,
            viewerRole: .junior,
            uid: accountService.currentUserID
        )
        _liveProject = State(initialValue: liveProject)
        _viewModel = State(initialValue: ApplyViewModel(
            liveProject: liveProject,
            repository: repository,
            accountService: accountService,
            juniorName: juniorName,
            junior: junior
        ))
    }

    var body: some View {
        ProjectDetailView(project: liveProject.project, viewerRole: .junior, liveProject: liveProject) {
            if viewModel.isChosen {
                Section {
                    Label("¡El senior te eligió! El proyecto ya está en «Mis proyectos».", systemImage: "checkmark.seal.fill")
                        .foregroundStyle(Color.brandGreen)
                }
            } else {
                applicationSections
            }
        }
        .task(id: liveProject.reloadToken) { await liveProject.load() }
        .task(id: viewModel.reloadToken) { await viewModel.load() }
        .onChange(of: viewModel.canWithdraw) { _, _ in
            viewModel.stateChanged()
        }
        .confirmationDialog("¿Retirar tu postulación?", isPresented: $viewModel.isConfirmingWithdrawal, titleVisibility: .visible) {
            Button("Retirar postulación", role: .destructive) {
                Task { await viewModel.withdraw() }
            }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("El senior dejará de verte entre los postulantes. Puedes volver a postular mientras no elija.")
        }
        .onChange(of: viewModel.errorMessage) { _, message in
            if let message {
                AccessibilityNotification.Announcement(message).post()
            }
        }
    }

    @ViewBuilder
    private var applicationSections: some View {
        Section("Coincidencias con tu perfil") {
            if viewModel.matches.isEmpty {
                Text("Ninguna")
                    .foregroundStyle(.secondary)
            } else {
                TagCloud(tags: viewModel.matches.map(\.name), tint: UserRole.junior.tint)
                    .padding(.vertical, 4)
            }
        }

        if let notice = viewModel.notice {
            Section {
                Label(notice, systemImage: "checkmark.circle.fill")
                    .foregroundStyle(Color.brandGreen)
            }
        }
        if let message = viewModel.errorMessage {
            Section {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red)
                    .font(.subheadline)
            }
        }

        switch viewModel.state {
        case .loading:
            Section {
                ProgressView("Revisando tu postulación…")
            }
        case .failed(let error):
            Section {
                Label(error.errorDescription ?? "No se pudo cargar tu postulación.", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                Button("Reintentar") {
                    viewModel.retry()
                }
            }
        case .none:
            Section {
                TextField("Mensaje para el senior (opcional)", text: $viewModel.message, axis: .vertical)
                    .disabled(!viewModel.canApply)
                Button {
                    Task { await viewModel.apply() }
                } label: {
                    HStack {
                        Label("Postular", systemImage: "hand.raised.fill")
                            .foregroundStyle(viewModel.canApply ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                        Spacer()
                        if viewModel.isSaving {
                            ProgressView()
                                .accessibilityLabel("Enviando postulación")
                        }
                    }
                }
                .disabled(!viewModel.canApply)
            } header: {
                Text("Postulación")
            } footer: {
                if let reason = viewModel.blockedReason {
                    Text(reason)
                } else {
                    Text("El senior verá tu nombre, tus tecnologías, tu experiencia y tu GitHub. Hasta \(ProjectLimits.maximumApplicationMessageLength) caracteres de mensaje.")
                }
            }
        case .applied(let application):
            Section {
                Label("Postulado", systemImage: "hand.raised.circle.fill")
                    .foregroundStyle(Color.brandGreen)
                    .font(.headline)
                if let message = application.message {
                    Text(message)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Button(role: .destructive) {
                    viewModel.requestWithdrawal()
                } label: {
                    HStack {
                        Label("Retirar postulación", systemImage: "xmark.circle")
                            .foregroundStyle(viewModel.canWithdraw ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
                        Spacer()
                        if viewModel.isSaving {
                            ProgressView()
                                .accessibilityLabel("Retirando postulación")
                        }
                    }
                }
                .disabled(!viewModel.canWithdraw)
            } header: {
                Text("Tu postulación")
            } footer: {
                if let reason = viewModel.stateLockReason {
                    Label(reason, systemImage: "lock.fill")
                } else {
                    Text("Si el senior te elige, el proyecto pasará a «Mis proyectos».")
                }
            }
        }
    }
}

#if DEBUG
#Preview("Proyectos del junior") {
    NavigationStack {
        JuniorProjectsView(
            repository: PreviewProjectRepository(projects: Project.previewProjects),
            accountService: .preview(),
            juniorName: "Diego Mamani",
            junior: JuniorProfile(experience: .lessThanOneYear, technologies: ["swift", "kotlin"], githubURL: "https://github.com/octocat", availability: nil)
        )
    }
}
#endif
