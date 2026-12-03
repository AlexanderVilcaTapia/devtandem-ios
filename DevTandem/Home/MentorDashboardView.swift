//
//  MentorDashboardView.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 24/11/26.
//

import SwiftUI

/// Panel de inicio del senior: su perfil y, en vivo, proyectos abiertos, sus propuestas en espera,
/// los proyectos asignados a él y su ganancia estimada (20 % del precio de los asignados).
struct MentorDashboardView: View {
    let name: String
    let mentor: MentorProfile

    @State private var viewModel: MentorDashboardViewModel

    init(name: String, mentor: MentorProfile, repository: ProjectRepository, accountService: AccountService) {
        self.name = name
        self.mentor = mentor
        _viewModel = State(initialValue: MentorDashboardViewModel(repository: repository, accountService: accountService))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                ProfileHeader(name: name, role: .mentor, greeting: "Hola,")
                profileCard

                if viewModel.uid == nil {
                    sessionMissingCard
                } else {
                    summaryCard
                    proposalsCard
                    assignedCard
                }
            }
            .padding()
        }
        .background(Color.screenBackground)
        .task(id: viewModel.open.reloadToken) {
            guard viewModel.uid != nil else { return }
            await viewModel.open.load()
        }
        .task(id: viewModel.assigned.reloadToken) {
            guard viewModel.uid != nil else { return }
            await viewModel.assigned.load()
        }
        .task(id: viewModel.proposalsTaskID) {
            guard viewModel.uid != nil else { return }
            await viewModel.loadProposals()
        }
    }

    // MARK: Perfil

    private var profileCard: some View {
        Card("Tu perfil de senior", systemImage: "checkmark.seal") {
            DetailRow(title: "Experiencia", value: mentor.experience.title, systemImage: "briefcase")
            if let availability = mentor.availability {
                DetailRow(title: "Revisión semanal", value: availability.title, systemImage: "clock")
            }
            GitHubLink(urlString: mentor.githubURL)
            Text("Tecnologías que revisas")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            TagCloud(tags: TechnologyBank.displayNames(mentor.technologies), tint: UserRole.mentor.tint)
        }
    }

    private var sessionMissingCard: some View {
        Card {
            Label(ProjectError.sessionMissing.errorDescription ?? "Tu sesión no está activa.", systemImage: "person.crop.circle.badge.exclamationmark")
                .foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Resumen

    private var summaryCard: some View {
        Card("Resumen", systemImage: "chart.pie") {
            AdaptiveStack {
                DashboardStat(
                    value: viewModel.openCount.map(String.init),
                    phase: viewModel.open.phase,
                    label: "Abiertos, reciben propuestas",
                    systemImage: "tray.full.fill"
                )
                DashboardStat(
                    value: viewModel.sentProposals.map { String($0.count) },
                    phase: viewModel.proposalsPhase,
                    label: "Propuestas enviadas en espera",
                    systemImage: "paperplane.fill",
                    tint: UserRole.mentor.tint
                )
            }
            AdaptiveStack {
                DashboardStat(
                    value: viewModel.assignedCount.map(String.init),
                    phase: viewModel.assigned.phase,
                    label: "Asignados a ti",
                    systemImage: "checkmark.seal.fill",
                    tint: .indigo
                )
                DashboardStat(
                    value: viewModel.estimatedEarnings.map(Money.soles),
                    phase: viewModel.assigned.phase,
                    label: "Ganancia estimada (20\u{00A0}%)",
                    systemImage: "banknote.fill",
                    tint: .brandGreen
                )
            }

            if let total = viewModel.assignedTotalPrice, let count = viewModel.assignedCount, count > 0 {
                Text("Ganancia estimada: tu 20\u{00A0}% del precio de \(count == 1 ? "tu proyecto asignado" : "tus \(count) proyectos asignados") (\(Money.soles(total)) en total). Se libera hito por hito; los pagos son simulados.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if viewModel.reachedLimit {
                Text("Cada lista cuenta como máximo \(ProjectQueries.maximumResults) proyectos.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            if viewModel.hasFailures {
                DashboardFailureRow(message: "Algunas cifras no se pudieron cargar.") {
                    viewModel.retryFailed()
                }
            }
        }
    }

    // MARK: Listas

    private var proposalsCard: some View {
        DashboardListCard(
            title: "Tus propuestas en espera",
            systemImage: "paperplane",
            phase: viewModel.proposalsPhase,
            items: viewModel.sentProposals ?? [],
            loadingText: "Buscando tus propuestas…",
            emptyMessage: "Aún no has enviado propuestas. Revisa los proyectos abiertos en la pestaña Proyectos.",
            footnote: "Puedes editarlas o retirarlas en la pestaña Proyectos mientras el cliente no elija.",
            onRetry: { viewModel.retryProposals() }
        ) { entry in
            DashboardProjectRow(
                title: entry.project.title,
                subtitle: "\(entry.project.company) · \(milestonesText(entry.value.milestones.count)) · \(DayCount.text(entry.value.totalDays))",
                amount: Money.soles(entry.value.price),
                amountCaption: "Tu 20\u{00A0}%: \(Money.soles(entry.value.priceBreakdown.senior))"
            )
        }
    }

    private var assignedCard: some View {
        DashboardListCard(
            title: "Asignados a ti",
            systemImage: "checkmark.seal",
            phase: viewModel.assigned.phase,
            items: viewModel.assigned.projects,
            loadingText: "Cargando tus proyectos…",
            emptyMessage: "Aún no te asignaron proyectos. Cuando un cliente acepte tu propuesta, aparecerá aquí.",
            footnote: viewModel.choosingJuniorCount.flatMap { $0 > 0 ? "Elige junior entre los postulantes en la pestaña Proyectos." : nil },
            onRetry: { viewModel.assigned.retry() }
        ) { project in
            DashboardProjectRow(
                title: project.title,
                subtitle: project.juniorName.map { "Junior: \($0)" } ?? "Eligiendo junior",
                status: project.status,
                amount: project.priceBreakdown.map { Money.soles($0.senior) },
                amountCaption: project.price.map { "20\u{00A0}% de \(Money.soles($0))" },
                amountTint: .brandGreen
            )
        }
    }

    private func milestonesText(_ count: Int) -> String {
        count == 1 ? "1 hito" : "\(count) hitos"
    }
}

#if DEBUG
private extension MentorDashboardView {
    @ViewBuilder
    static var preview: some View {
        let profile = UserProfile.previewMentor
        if case .mentor(let mentor) = profile.details {
            NavigationStack {
                MentorDashboardView(
                    name: profile.name,
                    mentor: mentor,
                    repository: PreviewProjectRepository(
                        projects: Project.previewProjects,
                        filtersByQuery: true,
                        ownEntryProjectIDs: ["vista-3"]
                    ),
                    accountService: .preview()
                )
                .navigationTitle("Inicio")
                .navigationBarTitleDisplayMode(.inline)
            }
        } else {
            Text("El perfil de vista previa no es de senior.")
        }
    }
}

#Preview("Mentor") {
    MentorDashboardView.preview
}

#Preview("Mentor · oscuro") {
    MentorDashboardView.preview
        .preferredColorScheme(.dark)
}

#Preview("Mentor · XXXL") {
    MentorDashboardView.preview
        .environment(\.dynamicTypeSize, .accessibility3)
}
#endif
