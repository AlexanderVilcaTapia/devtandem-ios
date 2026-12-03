//
//  MentorProjectsView.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 2/12/26.
//

import SwiftUI

/// Pestaña "Proyectos" del mentor: tabla UIKit con los proyectos abiertos y los que se asignó.
/// Al tocar uno abre el detalle, donde puede asignárselo y definir el stack.
struct MentorProjectsView: View {
    @State private var open: ProjectListViewModel
    @State private var mine: ProjectListViewModel
    @State private var selectedProjectID: String?

    private let repository: ProjectRepository
    private let accountService: AccountService
    private let mentorName: String

    private static let openSection = "open"
    private static let mineSection = "mine"

    init(repository: ProjectRepository, accountService: AccountService, mentorName: String) {
        self.repository = repository
        self.accountService = accountService
        self.mentorName = mentorName
        _open = State(initialValue: ProjectListViewModel(repository: repository, query: ProjectQueries.mentorOpen))
        _mine = State(initialValue: ProjectListViewModel(
            repository: repository,
            query: ProjectQueries.mentor(uid: accountService.currentUserID ?? "")
        ))
    }

    private var sections: [ProjectTableSection] {
        [
            ProjectTableSection(
                id: Self.openSection,
                title: "Abiertos, esperan mentor",
                state: open.state,
                emptyMessage: "No hay proyectos abiertos por ahora."
            ) { project in
                ProjectTableRow(projectID: project.id, title: project.title, subtitle: project.summaryLine)
            },
            ProjectTableSection(
                id: Self.mineSection,
                title: "Asignados a mí",
                state: mine.state,
                emptyMessage: "Aún no te asignaste ningún proyecto."
            ) { project in
                ProjectTableRow(
                    projectID: project.id,
                    title: project.title,
                    subtitle: project.summaryLine,
                    detail: project.techStackLine,
                    badge: project.status.title,
                    badgeStyle: project.status == .evaluated ? .neutral : .positive
                )
            }
        ]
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
                    sectionID == Self.openSection ? open.retry() : mine.retry()
                }
                .ignoresSafeArea(edges: .bottom)
            }
        }
        .navigationTitle("Proyectos")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: open.reloadToken) { await open.load() }
        .task(id: mine.reloadToken) { await mine.load() }
        .navigationDestination(item: $selectedProjectID) { id in
            if let project = (open.projects + mine.projects).first(where: { $0.id == id }) {
                MentorProjectDetailScreen(
                    project: project,
                    repository: repository,
                    accountService: accountService,
                    mentorName: mentorName
                )
                .id(id)
            } else {
                ContentUnavailableView(
                    "Este proyecto ya no está disponible",
                    systemImage: "tray",
                    description: Text("Otro mentor pudo haberlo evaluado.")
                )
            }
        }
    }
}

/// Detalle del proyecto para el mentor: si está abierto, define el stack y se lo asigna.
private struct MentorProjectDetailScreen: View {
    /// Versión en vivo del proyecto (llega de las listas).
    let project: Project
    @State private var viewModel: EvaluateProjectViewModel

    init(project: Project, repository: ProjectRepository, accountService: AccountService, mentorName: String) {
        self.project = project
        _viewModel = State(initialValue: EvaluateProjectViewModel(
            project: project,
            repository: repository,
            accountService: accountService,
            mentorName: mentorName
        ))
    }

    var body: some View {
        ProjectDetailView(project: project) {
            if viewModel.didEvaluate {
                Section {
                    Label("Te asignaste este proyecto. Ya está visible para los juniors.", systemImage: "checkmark.seal.fill")
                        .foregroundStyle(Color.brandGreen)
                }
            } else if project.status == .open {
                Section {
                    TechnologyPicker(selection: $viewModel.selection, isDisabled: viewModel.isSaving)
                } header: {
                    Text("Define el stack")
                } footer: {
                    Text("Elige de 1 a \(ProjectLimits.maximumTechnologies) tecnologías, con al menos una de iOS. Después el stack ya no se puede cambiar.")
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
                        viewModel.requestEvaluation()
                    } label: {
                        HStack {
                            Label("Asignarme y definir stack", systemImage: "checkmark.seal")
                            Spacer()
                            if viewModel.isSaving {
                                ProgressView()
                                    .accessibilityLabel("Asignando proyecto")
                            }
                        }
                    }
                    .disabled(!viewModel.canEvaluate)
                }
            }
        }
        .confirmationDialog("¿Asignarte este proyecto?", isPresented: $viewModel.isConfirming, titleVisibility: .visible) {
            Button("Asignarme") {
                Task { await viewModel.evaluate() }
            }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("Quedarás como mentor del proyecto y revisarás las entregas del junior.")
        }
        .onChange(of: viewModel.errorMessage) { _, message in
            if let message {
                AccessibilityNotification.Announcement(message).post()
            }
        }
    }
}

#if DEBUG
#Preview("Proyectos del mentor") {
    NavigationStack {
        MentorProjectsView(
            repository: PreviewProjectRepository(projects: Project.previewProjects),
            accountService: .preview(),
            mentorName: "Carmen Rojas"
        )
    }
}
#endif
