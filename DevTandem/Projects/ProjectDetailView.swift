//
//  ProjectDetailView.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 2/12/26.
//

import SwiftUI

/// Detalle de un proyecto: datos, presupuesto, stack, equipo e hitos con su pago en custodia.
/// Cada rol agrega sus acciones al final (proponer, comparar propuestas, postular o elegir junior).
struct ProjectDetailView<Actions: View>: View {
    let project: Project
    private let actions: Actions

    @Environment(\.viewerIdentity) private var viewer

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
                LabeledContent("Presupuesto de referencia") {
                    Text(Money.soles(project.referenceBudget))
                        .monospacedDigit()
                }
            }

            if !project.techStack.isEmpty {
                Section("Stack de la propuesta aceptada") {
                    TagCloud(tags: TechnologyBank.displayNames(project.techStack), tint: UserRole.mentor.tint)
                        .padding(.vertical, 4)
                }
            }

            Section("Equipo") {
                teamRow("Cliente", name: project.clientName, uid: project.clientId, role: .client)
                teamRow("Senior", name: project.mentorName, uid: project.mentorId, role: .mentor)
                teamRow("Junior", name: project.juniorName, uid: project.juniorId, role: .junior)
            }

            if let price = project.price {
                Section {
                    ForEach(Array(project.milestones.enumerated()), id: \.offset) { index, milestone in
                        MilestoneDetailRow(number: index + 1, milestone: milestone)
                    }
                    LabeledContent("Precio total") {
                        Text(Money.soles(price))
                            .font(.headline)
                            .monospacedDigit()
                    }
                    LabeledContent("Duración estimada", value: DayCount.text(project.totalDays))
                } header: {
                    Text("Hitos")
                } footer: {
                    Text("Cada monto queda en custodia hasta que se aprueba el hito. Los pagos de DevTándem son simulados.")
                }
            }

            actions
        }
        .navigationTitle("Proyecto")
        .navigationBarTitleDisplayMode(.inline)
    }
}

extension ProjectDetailView {
    /// Fila del equipo con avatar. Solo se ve la foto del usuario actual: las reglas no dejan leer
    /// perfiles ajenos, así que los demás muestran sus iniciales.
    private func teamRow(_ title: String, name: String?, uid: String?, role: UserRole) -> some View {
        LabeledContent(title) {
            if let name {
                HStack(spacing: 8) {
                    Text(name)
                    AvatarView(
                        name: name,
                        tint: role.tint,
                        size: 28,
                        photoBase64: uid != nil && uid == viewer.uid ? viewer.photoBase64 : nil,
                        font: .caption.weight(.bold)
                    )
                }
            } else {
                Text("Sin asignar")
            }
        }
    }
}

/// Fila de un hito con su monto, días, complejidad y el estado del pago.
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
            Text("\(DayCount.text(milestone.estimatedDays)) · Complejidad \(milestone.complexity.title.lowercased())")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Label(milestone.escrowStatus.title, systemImage: milestone.escrowStatus.symbolName)
                .font(.caption)
                .foregroundStyle(milestone.escrowStatus == .released ? Color.brandGreen : .orange)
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
        case .inProgress: return .brandGreen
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
