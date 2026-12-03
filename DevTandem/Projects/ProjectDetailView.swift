//
//  ProjectDetailView.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 2/12/26.
//

import SwiftUI

/// Detalle de un proyecto: datos, stack, equipo e hitos con su pago en custodia.
/// Cada rol agrega sus acciones al final (asignarse, tomar el proyecto o ninguna).
struct ProjectDetailView<Actions: View>: View {
    let project: Project
    private let actions: Actions

    init(project: Project, @ViewBuilder actions: () -> Actions) {
        self.project = project
        self.actions = actions()
    }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text(project.title)
                        .font(.title2.weight(.bold))
                        .fixedSize(horizontal: false, vertical: true)
                    Text(project.company)
                        .foregroundStyle(.secondary)
                    ProjectStatusBadge(status: project.status)
                }
                .padding(.vertical, 4)
                .accessibilityElement(children: .combine)
            }

            Section("Qué necesita el cliente") {
                Text(project.description)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !project.techStack.isEmpty {
                Section("Stack definido por el mentor") {
                    TagCloud(tags: TechnologyBank.displayNames(project.techStack), tint: UserRole.mentor.tint)
                        .padding(.vertical, 4)
                }
            }

            Section("Equipo") {
                LabeledContent("Cliente", value: project.clientName)
                LabeledContent("Mentor", value: project.mentorName ?? "Sin asignar")
                LabeledContent("Junior", value: project.juniorName ?? "Sin asignar")
            }

            Section {
                ForEach(Array(project.milestones.enumerated()), id: \.offset) { index, milestone in
                    MilestoneDetailRow(number: index + 1, milestone: milestone)
                }
                LabeledContent("Total") {
                    Text(Money.soles(project.totalAmount))
                        .font(.headline)
                        .monospacedDigit()
                }
            } header: {
                Text("Hitos")
            } footer: {
                Text("Cada monto queda en custodia hasta que se aprueba el hito. Los pagos de DevTándem son simulados.")
            }

            actions
        }
        .navigationTitle("Proyecto")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Fila de un hito con su monto y el estado del pago.
private struct MilestoneDetailRow: View {
    let number: Int
    let milestone: Milestone

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(number). \(milestone.title)")
                    .font(.body.weight(.medium))
                Spacer()
                Text(Money.soles(milestone.amount))
                    .monospacedDigit()
            }
            if !milestone.description.isEmpty {
                Text(milestone.description)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Label(milestone.status.title, systemImage: milestone.status.symbolName)
                .font(.caption)
                .foregroundStyle(milestone.status == .released ? Color.brandGreen : .orange)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

/// Estado del proyecto en una cápsula de color.
struct ProjectStatusBadge: View {
    let status: ProjectStatus

    private var tint: Color {
        switch status {
        case .open: return .orange
        case .evaluated: return .indigo
        case .inProgress: return .blue
        case .completed: return .brandGreen
        }
    }

    var body: some View {
        Text(status.title)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .foregroundStyle(tint)
            .background(tint.opacity(0.15), in: Capsule())
            .accessibilityLabel("Estado: \(status.title)")
    }
}

#if DEBUG
#Preview("Detalle de proyecto") {
    NavigationStack {
        ProjectDetailView(project: Project.previewProjects[0]) {
            EmptyView()
        }
    }
}
#endif
