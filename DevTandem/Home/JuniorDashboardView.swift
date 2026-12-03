//
//  JuniorDashboardView.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 24/11/26.
//

import SwiftUI

/// Panel de inicio del junior: su perfil y, en vivo, proyectos para él (según sus tecnologías),
/// sus postulaciones, sus proyectos en curso y su ganancia estimada (60 % del precio de los que están en curso).
struct JuniorDashboardView: View {
    let name: String
    let junior: JuniorProfile

    @State private var viewModel: JuniorDashboardViewModel

    /// Proyectos recomendados que se muestran en el Inicio; el resto está en la pestaña "Proyectos".
    private static let recommendedShown = 3

    init(name: String, junior: JuniorProfile, repository: ProjectRepository, accountService: AccountService) {
        self.name = name
        self.junior = junior
        _viewModel = State(initialValue: JuniorDashboardViewModel(repository: repository, accountService: accountService))
    }

    /// Tecnologías guardadas con el formato anterior (texto libre): con ellas no se puede postular.
    private var hasOutdatedTechnologies: Bool {
        junior.technologies.contains { TechnologyBank.technology(id: $0) == nil }
    }

    private var recommended: [DashboardEntry<Int>]? {
        viewModel.recommended(for: junior.technologies)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                ProfileHeader(name: name, role: .junior, greeting: "Hola,")
                profileCard

                if viewModel.uid == nil {
                    sessionMissingCard
                } else {
                    summaryCard
                    recommendedCard
                    applicationsCard
                    inProgressCard
                }
            }
            .padding()
        }
        .background(Color.screenBackground)
        .task(id: viewModel.available.reloadToken) {
            guard viewModel.uid != nil else { return }
            await viewModel.available.load()
        }
        .task(id: viewModel.mine.reloadToken) {
            guard viewModel.uid != nil else { return }
            await viewModel.mine.load()
        }
        .task(id: viewModel.applicationsTaskID) {
            guard viewModel.uid != nil else { return }
            await viewModel.loadApplications()
        }
    }

    // MARK: Perfil

    private var profileCard: some View {
        Card("Tu perfil", systemImage: "person.text.rectangle") {
            DetailRow(title: "Experiencia", value: junior.experience.title, systemImage: "graduationcap")
            if let availability = junior.availability {
                DetailRow(title: "Disponibilidad", value: availability.title, systemImage: "clock")
            }
            GitHubLink(urlString: junior.githubURL)
            Text("Tecnologías")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            TagCloud(tags: TechnologyBank.displayNames(junior.technologies), tint: .brandGreen)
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
                    value: recommended.map { String($0.count) },
                    phase: viewModel.available.phase,
                    label: "Para ti, con tus tecnologías",
                    systemImage: "sparkles"
                )
                DashboardStat(
                    value: viewModel.pendingApplications.map { String($0.count) },
                    phase: viewModel.applicationsPhase,
                    label: "Postulaciones en espera",
                    systemImage: "paperplane.fill",
                    tint: UserRole.junior.tint
                )
            }
            AdaptiveStack {
                DashboardStat(
                    value: viewModel.inProgress.map { String($0.count) },
                    phase: viewModel.mine.phase,
                    label: "Proyectos en curso",
                    systemImage: "hammer.fill",
                    tint: .indigo
                )
                DashboardStat(
                    value: viewModel.estimatedEarnings.map(Money.soles),
                    phase: viewModel.mine.phase,
                    label: "Ganancia estimada (60\u{00A0}%)",
                    systemImage: "banknote.fill",
                    tint: .brandGreen
                )
            }

            if let total = viewModel.inProgressTotalPrice, let count = viewModel.inProgress?.count, count > 0 {
                Text("Ganancia estimada: tu 60\u{00A0}% del precio de \(count == 1 ? "tu proyecto en curso" : "tus \(count) proyectos en curso") (\(Money.soles(total)) en total). Se libera hito por hito, cuando tu senior aprueba la entrega; los pagos son simulados.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if hasOutdatedTechnologies {
                Label("Tu perfil guarda tecnologías con un formato anterior. Actualízalas en Perfil → Editar perfil para poder postular.", systemImage: "exclamationmark.circle")
                    .font(.footnote)
                    .foregroundStyle(.orange)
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

    private var recommendedCard: some View {
        let all = recommended ?? []
        return DashboardListCard(
            title: "Para ti",
            systemImage: "sparkles",
            phase: viewModel.available.phase,
            items: Array(all.prefix(Self.recommendedShown)),
            loadingText: "Buscando proyectos para ti…",
            emptyMessage: emptyRecommendedMessage,
            footnote: all.count > Self.recommendedShown
                ? "Ves \(Self.recommendedShown) de \(all.count). El resto está en la pestaña Proyectos."
                : "Postula desde la pestaña Proyectos.",
            onRetry: { viewModel.available.retry() }
        ) { entry in
            DashboardProjectRow(
                title: entry.project.title,
                subtitle: "\(JuniorProjectsView.matchesText(entry.value)) · \(entry.project.mentorName.map { "Senior: \($0)" } ?? entry.project.company)",
                amount: entry.project.priceBreakdown.map { Money.soles($0.junior) },
                amountCaption: entry.project.price.map { "60\u{00A0}% de \(Money.soles($0))" },
                amountTint: .brandGreen
            )
        }
    }

    /// Sin recomendaciones: distingue "no hay proyectos" de "hay, pero ninguno usa tus tecnologías".
    private var emptyRecommendedMessage: String {
        let total = viewModel.availableCount ?? 0
        switch total {
        case 0:
            return "No hay proyectos esperando junior por ahora. Vuelve más tarde."
        case 1:
            return "Hay 1 proyecto con senior asignado, pero no usa tus tecnologías. Puedes revisarlo en la pestaña Proyectos."
        default:
            return "Hay \(total) proyectos con senior asignado, pero ninguno usa tus tecnologías. Puedes revisarlos en la pestaña Proyectos."
        }
    }

    private var applicationsCard: some View {
        DashboardListCard(
            title: "Tus postulaciones",
            systemImage: "paperplane",
            phase: viewModel.applicationsPhase,
            items: viewModel.pendingApplications ?? [],
            loadingText: "Buscando tus postulaciones…",
            emptyMessage: "Aún no has postulado a ningún proyecto. Elige uno de «Para ti» en la pestaña Proyectos.",
            footnote: "El senior elige a un junior entre los postulantes. Puedes retirarte mientras no elija.",
            onRetry: { viewModel.retryApplications() }
        ) { entry in
            DashboardProjectRow(
                title: entry.project.title,
                subtitle: entry.project.mentorName.map { "Senior: \($0) · esperando su elección" } ?? "Esperando la elección del senior",
                amount: entry.project.priceBreakdown.map { Money.soles($0.junior) },
                amountCaption: "tu 60\u{00A0}% si te elige",
                amountTint: .brandGreen
            )
        }
    }

    private var inProgressCard: some View {
        DashboardListCard(
            title: "En curso",
            systemImage: "hammer",
            phase: viewModel.mine.phase,
            items: viewModel.inProgress ?? [],
            loadingText: "Cargando tus proyectos…",
            emptyMessage: "Aún no te eligieron en ningún proyecto. Cuando un senior te elija, aparecerá aquí.",
            onRetry: { viewModel.mine.retry() }
        ) { project in
            DashboardProjectRow(
                title: project.title,
                subtitle: "\(project.mentorName.map { "Senior: \($0)" } ?? project.company) · \(project.releasedCount) de \(project.milestones.count) hitos liberados",
                status: project.status,
                amount: project.priceBreakdown.map { Money.soles($0.junior) },
                amountCaption: project.price.map { "60\u{00A0}% de \(Money.soles($0))" },
                amountTint: .brandGreen
            )
        }
    }
}

#if DEBUG
private extension JuniorDashboardView {
    @ViewBuilder
    static var preview: some View {
        let profile = UserProfile.previewJunior
        if case .junior(let junior) = profile.details {
            NavigationStack {
                JuniorDashboardView(
                    name: profile.name,
                    junior: junior,
                    repository: PreviewProjectRepository(
                        projects: Project.previewProjects,
                        filtersByQuery: true,
                        ownEntryProjectIDs: ["vista-2"]
                    ),
                    accountService: .preview()
                )
                .navigationTitle("Inicio")
                .navigationBarTitleDisplayMode(.inline)
            }
        } else {
            Text("El perfil de vista previa no es de junior.")
        }
    }
}

#Preview("Junior") {
    JuniorDashboardView.preview
}

#Preview("Junior · oscuro") {
    JuniorDashboardView.preview
        .preferredColorScheme(.dark)
}

#Preview("Junior · XXXL") {
    JuniorDashboardView.preview
        .environment(\.dynamicTypeSize, .accessibility3)
}
#endif
