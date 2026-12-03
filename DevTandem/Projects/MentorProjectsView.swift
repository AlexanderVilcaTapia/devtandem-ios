//
//  MentorProjectsView.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 2/12/26.
//

import SwiftUI

/// Pestaña "Proyectos" del senior: tabla UIKit con los proyectos abiertos (donde envía su propuesta)
/// y los asignados a él (cuando el cliente aceptó su propuesta).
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
                title: "Abiertos, reciben propuestas",
                state: open.state,
                emptyMessage: "No hay proyectos abiertos por ahora."
            ) { project in
                ProjectTableRow(projectID: project.id, title: project.title, subtitle: project.summaryLine)
            },
            ProjectTableSection(
                id: Self.mineSection,
                title: "Asignados a mí",
                state: mine.state,
                emptyMessage: "Aún no te asignaron ningún proyecto. Cuando un cliente acepte tu propuesta, aparecerá aquí."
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
                ProjectDetailView(project: project) {
                    EmptyView()
                }
                .id(id)
            } else {
                ContentUnavailableView(
                    "Este proyecto ya no está disponible",
                    systemImage: "tray",
                    description: Text("El cliente pudo haber aceptado otra propuesta.")
                )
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
