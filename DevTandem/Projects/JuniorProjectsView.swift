//
//  JuniorProjectsView.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 2/12/26.
//

import SwiftUI

/// Pestaña "Proyectos" del junior: tabla UIKit con los proyectos evaluados por un mentor
/// (con un badge de coincidencias con su perfil) y los que ya tomó.
struct JuniorProjectsView: View {
    @State private var available: ProjectListViewModel
    @State private var mine: ProjectListViewModel
    @State private var selectedProjectID: String?

    private let repository: ProjectRepository
    private let accountService: AccountService
    private let juniorName: String
    private let juniorTechnologies: [String]

    private static let availableSection = "available"
    private static let mineSection = "mine"

    init(repository: ProjectRepository, accountService: AccountService, juniorName: String, juniorTechnologies: [String]) {
        self.repository = repository
        self.accountService = accountService
        self.juniorName = juniorName
        self.juniorTechnologies = juniorTechnologies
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
                title: "Para ti, evaluados por un mentor",
                state: available.state,
                emptyMessage: "No hay proyectos evaluados por ahora. Vuelve más tarde."
            ) { project in
                let matches = project.record.sharedTechnologies(with: juniorTechnologies).count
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
                emptyMessage: "Aún no tomaste ningún proyecto."
            ) { project in
                ProjectTableRow(
                    projectID: project.id,
                    title: project.title,
                    subtitle: project.summaryLine,
                    detail: project.mentorName.map { "Mentor: \($0)" },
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
            if let project = (available.projects + mine.projects).first(where: { $0.id == id }) {
                JuniorProjectDetailScreen(
                    project: project,
                    repository: repository,
                    accountService: accountService,
                    juniorName: juniorName,
                    juniorTechnologies: juniorTechnologies
                )
                .id(id)
            } else {
                ContentUnavailableView(
                    "Este proyecto ya no está disponible",
                    systemImage: "tray",
                    description: Text("Otro junior pudo haberlo tomado.")
                )
            }
        }
    }
}

/// Detalle del proyecto para el junior: coincidencias con su perfil y "Tomar proyecto".
private struct JuniorProjectDetailScreen: View {
    /// Versión en vivo del proyecto (llega de las listas).
    let project: Project
    @State private var viewModel: TakeProjectViewModel

    init(
        project: Project,
        repository: ProjectRepository,
        accountService: AccountService,
        juniorName: String,
        juniorTechnologies: [String]
    ) {
        self.project = project
        _viewModel = State(initialValue: TakeProjectViewModel(
            project: project,
            repository: repository,
            accountService: accountService,
            juniorName: juniorName,
            juniorTechnologies: juniorTechnologies
        ))
    }

    var body: some View {
        ProjectDetailView(project: project, viewerRole: .junior) {
            if viewModel.didTake {
                Section {
                    Label("Tomaste este proyecto. Ya aparece en «Mis proyectos».", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(Color.brandGreen)
                }
            } else if project.status == .evaluated {
                Section("Coincidencias con tu perfil") {
                    if viewModel.matches.isEmpty {
                        Text("Ninguna")
                            .foregroundStyle(.secondary)
                    } else {
                        TagCloud(tags: viewModel.matches.map(\.name), tint: UserRole.junior.tint)
                            .padding(.vertical, 4)
                    }
                }

                if let message = viewModel.errorMessage {
                    Section {
                        Label(message, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                            .font(.subheadline)
                    }
                }

                Section {
                    Button {
                        viewModel.requestTake()
                    } label: {
                        HStack {
                            Label("Tomar proyecto", systemImage: "hand.raised.fill")
                            Spacer()
                            if viewModel.isSaving {
                                ProgressView()
                                    .accessibilityLabel("Tomando proyecto")
                            }
                        }
                    }
                    .disabled(!viewModel.canTake)
                } footer: {
                    if let reason = viewModel.blockedReason {
                        Text(reason)
                    }
                }
            }
        }
        .confirmationDialog("¿Tomar este proyecto?", isPresented: $viewModel.isConfirming, titleVisibility: .visible) {
            Button("Tomar proyecto") {
                Task { await viewModel.take() }
            }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("Te comprometes a entregar los hitos; el mentor revisará tu código antes de liberar cada pago.")
        }
        .onChange(of: viewModel.errorMessage) { _, message in
            if let message {
                AccessibilityNotification.Announcement(message).post()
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
            juniorTechnologies: ["swift", "kotlin"]
        )
    }
}
#endif
