//
//  ClientDashboardView.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 24/11/26.
//

import SwiftUI

/// Panel de inicio del cliente: datos de su empresa, resumen de pagos en custodia y sus proyectos
/// en vivo (con el estado de cada uno). El botón "+" abre el formulario para publicar un proyecto.
struct ClientDashboardView: View {
    let name: String
    let client: ClientProfile

    @State private var list: ProjectListViewModel
    /// Formulario abierto en la hoja. La hoja se presenta con `sheet(item:)` a partir de este valor:
    /// con `sheet(isPresented:)` + `if let`, la hoja se armaba antes de ver el ViewModel y quedaba en blanco.
    @State private var newProject: NewProjectViewModel?
    @State private var selectedProjectID: String?
    /// Aviso tras publicar un proyecto.
    @State private var publishedNotice: String?

    private let repository: ProjectRepository
    private let accountService: AccountService

    init(name: String, client: ClientProfile, repository: ProjectRepository, accountService: AccountService) {
        self.name = name
        self.client = client
        self.repository = repository
        self.accountService = accountService
        _list = State(initialValue: ProjectListViewModel(
            repository: repository,
            query: ProjectQueries.client(uid: accountService.currentUserID ?? "")
        ))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                ProfileHeader(name: name, role: .client, greeting: "Hola,")
                companyCard

                if let publishedNotice {
                    Label(publishedNotice, systemImage: "checkmark.circle.fill")
                        .font(.subheadline)
                        .foregroundStyle(Color.brandGreen)
                        .fixedSize(horizontal: false, vertical: true)
                }

                summaryCard

                SectionHeader(title: "Tus proyectos", subtitle: "Estado en vivo, avance por hitos y pago")
                projectsContent

                EscrowExplainerCard()
            }
            .padding()
        }
        .background(Color.screenBackground)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    startPublishing()
                } label: {
                    Label("Publicar proyecto", systemImage: "plus")
                }
            }
        }
        .sheet(item: $newProject) { viewModel in
            NewProjectView(viewModel: viewModel) {
                newProject = nil
            }
        }
        .task(id: list.reloadToken) { await list.load() }
        .navigationDestination(item: $selectedProjectID) { id in
            if let project = list.projects.first(where: { $0.id == id }) {
                ProjectDetailView(project: project) {
                    EmptyView()
                }
            } else {
                ContentUnavailableView("Este proyecto ya no está disponible", systemImage: "tray")
            }
        }
    }

    private func startPublishing() {
        publishedNotice = nil
        newProject = NewProjectViewModel(
            repository: repository,
            accountService: accountService,
            clientName: name,
            company: client.company
        ) { _ in
            newProject = nil
            publishedNotice = "Proyecto publicado. Un mentor senior lo revisará y definirá el stack."
        }
    }

    // MARK: Empresa

    private var companyCard: some View {
        Card("Tu empresa", systemImage: "building.2") {
            Text(client.company)
                .font(.title3.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
            DetailRow(title: "Rubro", value: client.industry.title, systemImage: "tag")
            DetailRow(title: "Tipo de proyecto", value: client.projectType.title, systemImage: "square.stack.3d.up")
            if let size = client.companySize {
                DetailRow(title: "Tamaño", value: size.title, systemImage: "person.3")
            }
        }
    }

    // MARK: Resumen

    private var summaryCard: some View {
        let milestones = list.projects.flatMap(\.record.milestones)
        let inEscrow = milestones.filter { $0.status != .released }.reduce(0) { $0 + $1.amount }
        let released = milestones.filter { $0.status == .released }.reduce(0) { $0 + $1.amount }

        return Card("Resumen", systemImage: "chart.pie") {
            AdaptiveStack {
                StatTile(value: "\(list.projects.count)", label: "Proyectos", systemImage: "folder.fill")
                StatTile(value: Money.soles(inEscrow), label: "En custodia", systemImage: "lock.fill", tint: .orange)
                StatTile(value: Money.soles(released), label: "Liberado", systemImage: "checkmark.circle.fill", tint: .brandGreen)
            }
        }
    }

    // MARK: Proyectos

    @ViewBuilder
    private var projectsContent: some View {
        switch list.state {
        case .loading:
            ProgressView("Cargando tus proyectos…")
                .frame(maxWidth: .infinity)
                .padding()
        case .empty:
            Card {
                Text("Aún no publicas proyectos.")
                    .font(.headline)
                Text("Publica uno con sus hitos: un mentor senior lo revisará y luego lo tomará un junior.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Publicar mi primer proyecto") {
                    startPublishing()
                }
                .buttonStyle(.borderedProminent)
            }
        case .failed(let error):
            Card {
                Label(error.errorDescription ?? "No se pudieron cargar tus proyectos.", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Reintentar") {
                    list.retry()
                }
                .buttonStyle(.bordered)
            }
        case .loaded(let projects):
            ForEach(projects) { project in
                Button {
                    selectedProjectID = project.id
                } label: {
                    ProjectCard(project: project)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Abre el detalle del proyecto")
            }
        }
    }
}

/// Tarjeta de un proyecto del cliente: estado, equipo, avance e hitos con su estado de pago.
private struct ProjectCard: View {
    let project: Project

    private var team: String {
        switch (project.mentorName, project.juniorName) {
        case (nil, _): return "Esperando que un mentor lo evalúe"
        case (let mentor?, nil): return "Mentor: \(mentor) · esperando junior"
        case (let mentor?, let junior?): return "Mentor: \(mentor) · Junior: \(junior)"
        }
    }

    var body: some View {
        Card(project.title, systemImage: "folder.fill") {
            ProjectStatusBadge(status: project.status)
            Text(team)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            ProgressBar(progress: project.progress, label: "Avance de \(project.title)", tint: .brandGreen)
            Text("\(project.releasedCount) de \(project.milestones.count) hitos liberados · Total \(Money.soles(project.totalAmount))")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Divider()

            ForEach(Array(project.milestones.enumerated()), id: \.offset) { _, milestone in
                MilestoneRow(milestone: milestone)
            }
        }
    }
}

/// Fila de un hito: estado del pago (ícono y texto), título y monto.
private struct MilestoneRow: View {
    let milestone: Milestone

    @ScaledMetric(relativeTo: .body) private var iconWidth: CGFloat = 24

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: milestone.status.symbolName)
                .foregroundStyle(milestone.status.tint)
                .frame(width: iconWidth)
            VStack(alignment: .leading, spacing: 2) {
                Text(milestone.title)
                    .font(.subheadline.weight(.medium))
                AdaptiveStack(spacing: 4) {
                    Text(milestone.status.title)
                        .foregroundStyle(milestone.status.tint)
                    Text(Money.soles(milestone.amount))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                .font(.footnote)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Explica la custodia por hitos. No es de muestra: describe cómo funciona el producto.
private struct EscrowExplainerCard: View {
    var body: some View {
        Card("¿Cómo funciona la custodia?", systemImage: "lock.shield") {
            step(1, "Depositas el monto del hito y queda retenido en custodia.")
            step(2, "El junior entrega y un mentor senior revisa el código.")
            step(3, "Cuando apruebas el hito, el pago se libera al junior.")
            Text("En esta versión los pagos son simulados: no se mueve dinero real.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func step(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(number)")
                .font(.footnote.weight(.bold))
                .foregroundStyle(Color.onAccent)
                .frame(minWidth: 22, minHeight: 22)
                .background(Color.accent, in: Circle())
                .accessibilityHidden(true)
            Text(text)
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Paso \(number): \(text)")
    }
}

extension EscrowStatus {
    /// Naranja mientras el dinero está retenido, azul en revisión y verde cuando se liberó.
    var tint: Color {
        switch self {
        case .funded: return .orange
        case .inReview: return .accent
        case .released: return .brandGreen
        }
    }
}

#if DEBUG
private extension ClientDashboardView {
    @ViewBuilder
    static var preview: some View {
        let profile = UserProfile.previewClient
        if case .client(let client) = profile.details {
            NavigationStack {
                ClientDashboardView(
                    name: profile.name,
                    client: client,
                    repository: PreviewProjectRepository(projects: Project.previewProjects),
                    accountService: .preview()
                )
                    .navigationTitle("Inicio")
                    .navigationBarTitleDisplayMode(.inline)
            }
        } else {
            Text("El perfil de vista previa no es de cliente.")
        }
    }
}

#Preview("Cliente") {
    ClientDashboardView.preview
}

#Preview("Cliente · oscuro") {
    ClientDashboardView.preview
        .preferredColorScheme(.dark)
}

#Preview("Cliente · XXXL") {
    ClientDashboardView.preview
        .environment(\.dynamicTypeSize, .accessibility3)
}
#endif
