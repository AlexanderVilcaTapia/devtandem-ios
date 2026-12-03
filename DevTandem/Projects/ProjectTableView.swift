//
//  ProjectTableView.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 2/12/26.
//

import SwiftUI

/// Hospeda `ProjectTableViewController` (UIKit) dentro de una pantalla SwiftUI.
struct ProjectTableView: UIViewControllerRepresentable {
    let sections: [ProjectTableSection]
    let onSelect: (String) -> Void
    let onRetry: (String) -> Void

    func makeUIViewController(context: Context) -> ProjectTableViewController {
        ProjectTableViewController(style: .insetGrouped)
    }

    func updateUIViewController(_ controller: ProjectTableViewController, context: Context) {
        controller.onSelect = onSelect
        controller.onRetry = onRetry
        controller.apply(sections)
    }
}

extension ProjectTableSection {
    /// Sección a partir del estado de una lista en vivo.
    init(
        id: String,
        title: String,
        state: ProjectListViewModel.State,
        emptyMessage: String,
        row: (Project) -> ProjectTableRow
    ) {
        let content: Content
        switch state {
        case .loading:
            content = .loading
        case .empty:
            content = .message(emptyMessage)
        case .failed(let error):
            content = .error(error.errorDescription ?? "No se pudo cargar la lista.")
        case .loaded(let projects):
            content = .rows(projects.map(row))
        }
        self.init(id: id, title: title, content: content)
    }
}

extension Project {
    /// Resumen de una línea: empresa y presupuesto de referencia; con senior asignado, hitos y precio.
    var summaryLine: String {
        guard let price = record.price else {
            return "\(record.company) · Presupuesto ref. \(Money.soles(record.referenceBudget))"
        }
        let milestones = record.milestones.count == 1 ? "1 hito" : "\(record.milestones.count) hitos"
        return "\(record.company) · \(milestones) · \(Money.soles(price))"
    }

    /// Nombres del stack, separados por comas (vacío si aún no hay stack).
    var techStackLine: String? {
        record.techStack.isEmpty ? nil : TechnologyBank.displayNames(record.techStack).joined(separator: ", ")
    }
}
