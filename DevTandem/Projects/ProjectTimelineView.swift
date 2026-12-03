//
//  ProjectTimelineView.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 2/12/26.
//

import SwiftUI

/// Línea de tiempo del estado de un proyecto: publicado → recibiendo propuestas → senior asignado
/// → junior elegido (en curso). Los pasos hechos van en verde y el actual, resaltado.
struct ProjectTimelineView: View {
    let project: Project

    private struct Step: Identifiable {
        let id: Int
        let title: String
        let detail: String
        let isDone: Bool
        let isCurrent: Bool
    }

    private var steps: [Step] {
        let status = project.status
        return [
            Step(
                id: 0,
                title: "Publicado",
                detail: "\(project.company) · \(Self.dateText(project.createdAt))",
                isDone: true,
                isCurrent: false
            ),
            Step(
                id: 1,
                title: "Recibiendo propuestas",
                detail: status == .open ? "Los seniors envían stack, hitos y precio" : "El cliente aceptó una propuesta",
                isDone: status != .open,
                isCurrent: status == .open
            ),
            Step(
                id: 2,
                title: "Senior asignado",
                detail: project.mentorName.map { status == .evaluated ? "\($0) elige junior entre los postulantes" : $0 } ?? "Pendiente",
                isDone: status == .inProgress,
                isCurrent: status == .evaluated
            ),
            Step(
                id: 3,
                title: "Junior elegido · en curso",
                detail: project.juniorName.map { name in
                    project.takenAt.map { "\(name) · \(Self.dateText($0))" } ?? name
                } ?? "Pendiente",
                isDone: status == .inProgress,
                isCurrent: false
            )
        ]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(steps) { step in
                HStack(alignment: .top, spacing: 12) {
                    VStack(spacing: 0) {
                        marker(for: step)
                        if step.id < steps.count - 1 {
                            Rectangle()
                                .fill(step.isDone ? Color.brandGreen : Color.secondary.opacity(0.3))
                                .frame(width: 2)
                                .frame(minHeight: 22, maxHeight: .infinity)
                        }
                    }
                    .frame(width: 22)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(step.title)
                            .font(.subheadline.weight(step.isCurrent ? .bold : .medium))
                            .foregroundStyle(step.isDone || step.isCurrent ? .primary : .secondary)
                        Text(step.detail)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.bottom, step.id < steps.count - 1 ? 12 : 0)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(step.title), \(step.isDone ? "hecho" : step.isCurrent ? "paso actual" : "pendiente"). \(step.detail)")
            }
        }
        .padding(.vertical, 4)
        .animation(.easeInOut, value: project.status)
    }

    @ViewBuilder
    private func marker(for step: Step) -> some View {
        if step.isDone {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(Color.brandGreen)
                .font(.body)
                .transition(.scale.combined(with: .opacity))
        } else if step.isCurrent {
            Image(systemName: "circle.inset.filled")
                .foregroundStyle(Color.accent)
                .font(.body)
                .symbolEffect(.pulse)
        } else {
            Image(systemName: "circle")
                .foregroundStyle(.secondary)
                .font(.body)
        }
    }

    private static func dateText(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated).year().locale(Locale(identifier: "es_PE")))
    }
}

#if DEBUG
#Preview("Línea de tiempo") {
    List {
        ForEach(Project.previewProjects) { project in
            Section(project.status.title) {
                ProjectTimelineView(project: project)
            }
        }
    }
}
#endif
