//
//  DashboardComponents.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 2/12/26.
//

import SwiftUI

/// Estado de una parte del panel de inicio que depende de datos en vivo.
nonisolated enum DashboardPhase: Equatable {
    case loading
    /// Mensaje en español para la UI.
    case failed(String)
    case ready

    /// Junta varias fuentes: si una falló, falla; si alguna carga, carga; si no, está lista.
    static func combined(_ phases: [DashboardPhase]) -> DashboardPhase {
        if let failure = phases.first(where: { if case .failed = $0 { return true } else { return false } }) {
            return failure
        }
        return phases.contains(.loading) ? .loading : .ready
    }

    var isFailed: Bool {
        if case .failed = self { return true }
        return false
    }
}

extension ProjectListViewModel {
    /// Estado de la lista para el panel de inicio.
    var phase: DashboardPhase {
        switch state {
        case .loading: return .loading
        case .failed(let error): return .failed(error.errorDescription ?? "No se pudieron cargar los proyectos.")
        case .empty, .loaded: return .ready
        }
    }
}

extension OwnEntriesViewModel {
    /// Estado de las lecturas por proyecto para el panel de inicio.
    var phase: DashboardPhase {
        switch state {
        case .loading: return .loading
        case .failed(let error): return .failed(error.errorDescription ?? "No se pudieron cargar tus datos.")
        case .loaded: return .ready
        }
    }
}

/// Proyecto de una lista del panel junto con lo que el usuario guardó en él (su propuesta o su postulación).
nonisolated struct DashboardEntry<Value: Equatable>: Identifiable, Equatable {
    let project: Project
    let value: Value
    var id: String { project.id }
}

/// Cifra del panel. Sin valor muestra "…" mientras carga y "—" si falló: nunca un cero que no es real.
struct DashboardStat: View {
    let value: String?
    let phase: DashboardPhase
    let label: String
    let systemImage: String
    var tint: Color = .accent

    var body: some View {
        StatTile(
            value: value ?? (phase.isFailed ? "—" : "…"),
            label: label,
            systemImage: systemImage,
            tint: tint,
            accessibilityValue: value == nil ? (phase.isFailed ? "no disponible" : "cargando") : nil
        )
    }
}

/// Aviso de que una o más cifras no se pudieron cargar, con "Reintentar".
struct DashboardFailureRow: View {
    let message: String
    let onRetry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .font(.subheadline)
                .foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)
            Button("Reintentar", action: onRetry)
                .buttonStyle(.bordered)
        }
    }
}

/// Tarjeta con una lista en vivo del panel: carga, error con "Reintentar", estado vacío o filas.
struct DashboardListCard<Item: Identifiable, Row: View>: View {
    let title: String
    let systemImage: String
    let phase: DashboardPhase
    let items: [Item]
    let loadingText: String
    let emptyMessage: String
    var footnote: String? = nil
    let onRetry: () -> Void
    @ViewBuilder let row: (Item) -> Row

    var body: some View {
        Card(title, systemImage: systemImage) {
            switch phase {
            case .loading:
                ProgressView(loadingText)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            case .failed(let message):
                DashboardFailureRow(message: message, onRetry: onRetry)
            case .ready:
                if items.isEmpty {
                    Text(emptyMessage)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        if index > 0 {
                            Divider()
                        }
                        row(item)
                    }
                    if let footnote {
                        Text(footnote)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }
}

/// Fila de un proyecto en el panel: título, una línea de contexto, estado opcional y un monto destacado.
struct DashboardProjectRow: View {
    let title: String
    let subtitle: String
    var status: ProjectStatus? = nil
    /// Monto destacado (por ejemplo, la parte que le toca a quien mira).
    var amount: String? = nil
    var amountCaption: String? = nil
    var amountTint: Color = .primary

    var body: some View {
        AdaptiveStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Text(subtitle)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let status {
                    ProjectStatusBadge(status: status)
                }
            }
            Spacer(minLength: 0)
            if let amount {
                VStack(alignment: .trailing, spacing: 2) {
                    Text(amount)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(amountTint)
                        .monospacedDigit()
                    if let amountCaption {
                        Text(amountCaption)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

#if DEBUG
#Preview("Componentes del panel") {
    ScrollView {
        VStack(spacing: 16) {
            Card("Resumen", systemImage: "chart.pie") {
                AdaptiveStack {
                    DashboardStat(value: "3", phase: .ready, label: "Abiertos", systemImage: "tray")
                    DashboardStat(value: nil, phase: .loading, label: "Propuestas", systemImage: "paperplane")
                    DashboardStat(value: nil, phase: .failed("Sin conexión"), label: "Asignados", systemImage: "checkmark.seal")
                }
                DashboardFailureRow(message: "Algunas cifras no se pudieron cargar.") {}
            }
            DashboardListCard(
                title: "Asignados a ti",
                systemImage: "checkmark.seal",
                phase: .ready,
                items: Project.previewProjects,
                loadingText: "Cargando…",
                emptyMessage: "Aún no tienes proyectos.",
                onRetry: {}
            ) { project in
                DashboardProjectRow(
                    title: project.title,
                    subtitle: project.company,
                    status: project.status,
                    amount: Money.soles(project.price ?? project.referenceBudget),
                    amountCaption: "precio"
                )
            }
        }
        .padding()
    }
    .background(Color.screenBackground)
}
#endif
