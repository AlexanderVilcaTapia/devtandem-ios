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
    /// Proyecto tal como estaba al abrirlo. Desde ahí el detalle lo sigue en vivo por su cuenta,
    /// aunque salga de la lista (por ejemplo, al aceptar el cliente otra propuesta).
    @State private var openedProject: Project?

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
                    openedProject = (open.projects + mine.projects).first { $0.id == id }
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
            if let project = openedProject, project.id == id {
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
                    description: Text("El cliente pudo haber aceptado otra propuesta.")
                )
            }
        }
    }
}

/// Detalle del proyecto para el senior: enviar su propuesta, editarla o retirarla mientras el proyecto
/// esté abierto; si el cliente la aceptó, queda fija (vinculante) y el senior elige junior entre los postulantes.
private struct MentorProjectDetailScreen: View {
    /// El proyecto en vivo: un solo listener que comparten la propuesta, el editor y los postulantes.
    @State private var liveProject: LiveProjectViewModel
    @State private var viewModel: MentorProposalViewModel
    @State private var applicants: ApplicantsViewModel

    init(project: Project, repository: ProjectRepository, accountService: AccountService, mentorName: String) {
        let liveProject = LiveProjectViewModel(
            project: project,
            repository: repository,
            viewerRole: .mentor,
            uid: accountService.currentUserID
        )
        _liveProject = State(initialValue: liveProject)
        _viewModel = State(initialValue: MentorProposalViewModel(
            liveProject: liveProject,
            repository: repository,
            accountService: accountService,
            mentorName: mentorName
        ))
        _applicants = State(initialValue: ApplicantsViewModel(project: project, repository: repository))
    }

    private var project: Project { liveProject.project }

    var body: some View {
        ProjectDetailView(project: project, viewerRole: .mentor, liveProject: liveProject) {
            if viewModel.isAccepted {
                Section {
                    Label("El cliente aceptó tu propuesta. Es vinculante: ya no se puede editar ni retirar.", systemImage: "checkmark.seal.fill")
                        .foregroundStyle(Color.brandGreen)
                }
                if project.status == .evaluated || applicants.chosenName != nil {
                    ApplicantsSection(viewModel: applicants)
                }
            } else {
                proposalSections
            }
        }
        .task(id: liveProject.reloadToken) { await liveProject.load() }
        .task(id: viewModel.reloadToken) { await viewModel.load() }
        .task(id: "\(applicants.reloadToken)-\(project.status.rawValue)") {
            // Solo el senior asignado puede leer las postulaciones, y solo importan mientras elige.
            // El id incluye el estado: si el cliente acepta con la pantalla abierta, empieza a escuchar.
            if viewModel.isAccepted && project.status == .evaluated {
                await applicants.load()
            }
        }
        .onChange(of: project) { _, updated in
            applicants.project = updated
        }
        .onChange(of: viewModel.canChange) { _, _ in
            viewModel.stateChanged()
        }
        .sheet(item: $viewModel.editor) { editor in
            ProposalEditorView(viewModel: editor) {
                viewModel.editor = nil
            }
        }
        .confirmationDialog("¿Retirar tu propuesta?", isPresented: $viewModel.isConfirmingWithdrawal, titleVisibility: .visible) {
            Button("Retirar propuesta", role: .destructive) {
                Task { await viewModel.withdraw() }
            }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("El cliente dejará de verla. Puedes enviar otra mientras el proyecto siga abierto.")
        }
        .onChange(of: viewModel.errorMessage) { _, message in
            if let message {
                AccessibilityNotification.Announcement(message).post()
            }
        }
    }

    @ViewBuilder
    private var proposalSections: some View {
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
                ProgressView("Revisando tu propuesta…")
            }
        case .failed(let error):
            Section {
                Label(error.errorDescription ?? "No se pudo cargar tu propuesta.", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                Button("Reintentar") {
                    viewModel.retry()
                }
            }
        case .none:
            Section {
                Button {
                    viewModel.startEditing()
                } label: {
                    Label("Enviar propuesta", systemImage: "paperplane.fill")
                }
                .disabled(!viewModel.canChange)
            } footer: {
                if let reason = viewModel.lockReason {
                    Label(reason, systemImage: "lock.fill")
                } else {
                    Text("Propón el stack, de 1 a \(ProjectLimits.maximumMilestones) hitos y tu precio. El cliente compara todas las propuestas y elige una.")
                }
            }
        case .sent(let proposal):
            Section {
                Label("Propuesta enviada", systemImage: "paperplane.circle.fill")
                    .foregroundStyle(Color.brandGreen)
                    .font(.headline)
                Text(proposal.message)
                    .fixedSize(horizontal: false, vertical: true)
                TagCloud(tags: TechnologyBank.displayNames(proposal.techStack), tint: UserRole.mentor.tint)
                    .padding(.vertical, 4)
                ForEach(Array(proposal.milestones.enumerated()), id: \.offset) { index, plan in
                    MilestonePlanRow(number: index + 1, plan: plan)
                }
                LabeledContent("Duración estimada", value: DayCount.text(proposal.totalDays))
                PriceBreakdownCard(breakdown: proposal.priceBreakdown, viewerRole: .mentor)
            } header: {
                Text("Tu propuesta")
            } footer: {
                if let reason = viewModel.lockReason {
                    Label(reason, systemImage: "lock.fill")
                } else {
                    Text("Puedes editarla o retirarla mientras el cliente no elija. Si la acepta, es vinculante.")
                }
            }

            Section {
                Button {
                    viewModel.startEditing()
                } label: {
                    Label("Editar propuesta", systemImage: "pencil")
                }
                .disabled(!viewModel.canChange)
                Button(role: .destructive) {
                    viewModel.requestWithdrawal()
                } label: {
                    HStack {
                        Label("Retirar propuesta", systemImage: "trash")
                        Spacer()
                        if viewModel.isWithdrawing {
                            ProgressView()
                                .accessibilityLabel("Retirando propuesta")
                        }
                    }
                }
                .disabled(!viewModel.canChange)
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
