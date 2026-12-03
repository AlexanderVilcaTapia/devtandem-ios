//
//  ProposalComparisonView.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 2/12/26.
//

import SwiftUI

/// Comparador de propuestas del cliente: de la más barata a la más cara, con senior, stack, total,
/// días, reparto e hitos de cada una. "Aceptar propuesta" pide confirmación porque es vinculante.
struct ProposalComparisonView: View {
    @State private var viewModel: ProposalComparisonViewModel
    @Environment(\.dismiss) private var dismiss

    /// `liveProject` es el listener del detalle: si el proyecto deja de estar abierto, todo se bloquea.
    init(liveProject: LiveProjectViewModel, repository: ProjectRepository) {
        _viewModel = State(initialValue: ProposalComparisonViewModel(
            project: liveProject.project,
            liveProject: liveProject,
            repository: repository
        ))
    }

    var body: some View {
        List {
            if let liveProject = viewModel.liveProject {
                LiveProjectStatusSection(liveProject: liveProject)
            }

            if let reason = viewModel.lockReason, viewModel.liveProject?.blockedReason == nil {
                Section {
                    Label(reason, systemImage: "lock.fill")
                        .foregroundStyle(.orange)
                }
            }

            Section {
                LabeledContent("Proyecto", value: viewModel.project.title)
                LabeledContent("Tu presupuesto de referencia") {
                    Text(Money.soles(viewModel.project.referenceBudget))
                        .monospacedDigit()
                }
            } footer: {
                Text("Ordenadas de la más barata a la más cara. Al aceptar una, el senior queda asignado y las demás ya no se pueden elegir.")
            }

            if let name = viewModel.acceptedMentorName {
                Section {
                    Label("Aceptaste la propuesta de \(name). Ahora el senior elegirá a un junior entre los postulantes.", systemImage: "checkmark.seal.fill")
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

            content
        }
        .navigationTitle("Propuestas")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: viewModel.reloadToken) { await viewModel.load() }
        .followingLiveProject(viewModel.liveProject)
        .alert(
            "¿Aceptar esta propuesta?",
            isPresented: Binding(
                get: { viewModel.pendingAcceptance != nil },
                set: { if !$0 { viewModel.pendingAcceptance = nil } }
            ),
            presenting: viewModel.pendingAcceptance
        ) { proposal in
            Button("Aceptar propuesta") {
                Task { await viewModel.accept(proposal) }
            }
            Button("Cancelar", role: .cancel) {}
        } message: { proposal in
            Text("Es vinculante: \(proposal.mentorName) queda asignado como senior por \(Money.soles(proposal.price)) en \(proposal.milestones.count == 1 ? "1 hito" : "\(proposal.milestones.count) hitos"). Después no podrás elegir otra propuesta.")
        }
        .onChange(of: viewModel.errorMessage) { _, message in
            if let message {
                AccessibilityNotification.Announcement(message).post()
            }
        }
        .onChange(of: viewModel.canAccept) { _, _ in
            viewModel.stateChanged()
        }
        .onChange(of: viewModel.shouldReturnToDetail) { _, shouldReturn in
            if shouldReturn {
                AccessibilityNotification.Announcement("El proyecto ya tiene senior asignado.").post()
                dismiss()
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch viewModel.state {
        case .loading:
            Section {
                ProgressView("Cargando propuestas…")
            }
        case .failed(let error):
            Section {
                Label(error.errorDescription ?? "No se pudieron cargar las propuestas.", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                Button("Reintentar") {
                    viewModel.retry()
                }
            }
        case .loaded(let proposals) where proposals.isEmpty:
            Section {
                ContentUnavailableView(
                    "Aún no hay propuestas",
                    systemImage: "tray",
                    description: Text("Los seniors verán tu proyecto y enviarán sus propuestas. Aparecerán aquí en vivo.")
                )
            }
        case .loaded(let proposals):
            ForEach(Array(proposals.enumerated()), id: \.element.id) { index, proposal in
                proposalSection(proposal, isCheapest: index == 0 && proposals.count > 1)
            }
        }
    }

    private func proposalSection(_ proposal: Proposal, isCheapest: Bool) -> some View {
        Section {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(proposal.mentorName)
                        .font(.headline)
                    Text("\(Money.soles(proposal.price)) · \(DayCount.text(proposal.totalDays))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                Spacer()
                if isCheapest {
                    Text("Más económica")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .foregroundStyle(Color.brandGreen)
                        .background(Color.brandGreen.opacity(0.15), in: Capsule())
                }
            }
            .accessibilityElement(children: .combine)

            Text(proposal.message)
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)

            TagCloud(tags: TechnologyBank.displayNames(proposal.techStack), tint: UserRole.mentor.tint)
                .padding(.vertical, 4)

            ForEach(Array(proposal.milestones.enumerated()), id: \.offset) { index, plan in
                MilestonePlanRow(number: index + 1, plan: plan)
            }

            PriceBreakdownCard(breakdown: proposal.priceBreakdown, viewerRole: .client)

            Button {
                viewModel.requestAcceptance(of: proposal)
            } label: {
                HStack {
                    Label("Aceptar propuesta", systemImage: "checkmark.seal")
                    Spacer()
                    if viewModel.acceptingMentorID == proposal.mentorId {
                        ProgressView()
                            .accessibilityLabel("Aceptando propuesta")
                    }
                }
            }
            .disabled(!viewModel.canAccept)
        } header: {
            Text("Propuesta de \(proposal.mentorName)")
        }
    }
}

/// "N propuestas" en vivo para la tarjeta de un proyecto abierto del cliente.
struct ProposalCountLabel: View {
    @State private var viewModel: ProposalComparisonViewModel

    init(project: Project, repository: ProjectRepository) {
        _viewModel = State(initialValue: ProposalComparisonViewModel(project: project, repository: repository))
    }

    var body: some View {
        Group {
            switch viewModel.state {
            case .loading:
                Label("Contando propuestas…", systemImage: "tray")
                    .foregroundStyle(.secondary)
            case .failed:
                Label("No se pudieron contar las propuestas", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
            case .loaded:
                Label(viewModel.countText ?? "", systemImage: viewModel.proposals.isEmpty ? "tray" : "tray.full.fill")
                    .foregroundStyle(viewModel.proposals.isEmpty ? Color.secondary : Color.accent)
                    .contentTransition(.numericText())
            }
        }
        .font(.footnote.weight(.semibold))
        .task(id: viewModel.reloadToken) { await viewModel.load() }
    }
}

#if DEBUG
#Preview("Comparador") {
    let repository = PreviewProjectRepository(projects: Project.previewProjects)
    let liveProject = LiveProjectViewModel(
        project: Project.previewProjects[2],
        repository: repository,
        viewerRole: .client,
        uid: "uid-vista-previa"
    )
    NavigationStack {
        ProposalComparisonView(liveProject: liveProject, repository: repository)
    }
    .task { await liveProject.load() }
}
#endif
