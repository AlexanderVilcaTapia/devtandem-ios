//
//  ProjectTableViewController.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 2/12/26.
//

import UIKit

/// Fila de proyecto ya preparada para mostrar en la tabla.
/// Es `nonisolated` y `Sendable`: el diffable data source exige identificadores así.
nonisolated struct ProjectTableRow: Hashable, Sendable {
    enum BadgeStyle: Hashable, Sendable {
        case positive
        case neutral
        case warning
    }

    let projectID: String
    let title: String
    let subtitle: String
    let detail: String?
    let badge: String?
    let badgeStyle: BadgeStyle

    init(projectID: String, title: String, subtitle: String, detail: String? = nil, badge: String? = nil, badgeStyle: BadgeStyle = .neutral) {
        self.projectID = projectID
        self.title = title
        self.subtitle = subtitle
        self.detail = detail
        self.badge = badge
        self.badgeStyle = badgeStyle
    }
}

/// Sección de la tabla con su contenido: cargando, mensaje (lista vacía), error o filas.
nonisolated struct ProjectTableSection: Hashable, Sendable {
    enum Content: Hashable, Sendable {
        case loading
        case message(String)
        case error(String)
        case rows([ProjectTableRow])
    }

    let id: String
    let title: String
    let content: Content
}

/// Lista de proyectos en UIKit: `UITableViewController` con `UITableViewDiffableDataSource`.
/// Se hospeda en SwiftUI con `ProjectTableView`. Cada sección muestra su propio estado
/// (cargando, vacía o error con "Toca para reintentar"), así una lista que falla no oculta a la otra.
final class ProjectTableViewController: UITableViewController {

    /// Elemento de la tabla. Lleva el id de la sección para que un proyecto que pasa de una lista
    /// a otra nunca quede repetido en el snapshot (los identificadores deben ser únicos).
    nonisolated enum Item: Hashable, Sendable {
        case project(sectionID: String, row: ProjectTableRow)
        case loading(sectionID: String)
        case message(sectionID: String, text: String)
        case error(sectionID: String, text: String)
    }

    /// Se llama con el id del proyecto tocado.
    var onSelect: ((String) -> Void)?
    /// Se llama con el id de la sección cuyo error se tocó.
    var onRetry: ((String) -> Void)?

    private static let cellID = "ProjectCell"
    private var dataSource: DataSource?
    /// Secciones recibidas antes de que la vista cargara.
    private var pendingSections: [ProjectTableSection]?

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: Self.cellID)
        tableView.backgroundColor = .systemGroupedBackground
        tableView.accessibilityIdentifier = "projects.table"

        let dataSource = DataSource(tableView: tableView) { [weak self] tableView, indexPath, item in
            let cell = tableView.dequeueReusableCell(withIdentifier: Self.cellID, for: indexPath)
            self?.configure(cell, with: item)
            return cell
        }
        dataSource.defaultRowAnimation = .fade
        self.dataSource = dataSource

        if let pendingSections {
            self.pendingSections = nil
            apply(pendingSections, animated: false)
        }
    }

    /// Muestra las secciones. Con animación solo si la tabla ya está en pantalla.
    func apply(_ sections: [ProjectTableSection], animated: Bool = true) {
        guard isViewLoaded, let dataSource else {
            pendingSections = sections
            return
        }
        var snapshot = NSDiffableDataSourceSnapshot<String, Item>()
        snapshot.appendSections(sections.map(\.id))
        for section in sections {
            snapshot.appendItems(Self.items(for: section), toSection: section.id)
        }
        dataSource.titles = Dictionary(uniqueKeysWithValues: sections.map { ($0.id, $0.title) })
        dataSource.apply(snapshot, animatingDifferences: animated && view.window != nil)
    }

    private static func items(for section: ProjectTableSection) -> [Item] {
        switch section.content {
        case .loading:
            return [.loading(sectionID: section.id)]
        case .message(let text):
            return [.message(sectionID: section.id, text: text)]
        case .error(let text):
            return [.error(sectionID: section.id, text: text)]
        case .rows(let rows):
            return rows.map { .project(sectionID: section.id, row: $0) }
        }
    }

    // MARK: - Celdas

    private func configure(_ cell: UITableViewCell, with item: Item) {
        cell.accessoryView = nil
        cell.accessoryType = .none
        cell.selectionStyle = .none
        cell.accessibilityTraits = .staticText
        cell.accessibilityLabel = nil

        switch item {
        case .project(_, let row):
            var content = UIListContentConfiguration.subtitleCell()
            content.text = row.title
            content.textProperties.font = .preferredFont(forTextStyle: .headline)
            content.textProperties.numberOfLines = 0
            content.secondaryText = [row.subtitle, row.detail].compactMap { $0 }.joined(separator: "\n")
            content.secondaryTextProperties.color = .secondaryLabel
            content.secondaryTextProperties.numberOfLines = 0
            content.textToSecondaryTextVerticalPadding = 4
            cell.contentConfiguration = content

            if let badge = row.badge {
                cell.accessoryView = BadgeLabel(text: badge, style: row.badgeStyle)
            } else {
                cell.accessoryType = .disclosureIndicator
            }
            cell.selectionStyle = .default
            cell.accessibilityTraits = .button
            cell.accessibilityLabel = [row.title, row.subtitle, row.detail, row.badge].compactMap { $0 }.joined(separator: ", ")

        case .loading:
            var content = UIListContentConfiguration.cell()
            content.text = "Cargando…"
            content.textProperties.color = .secondaryLabel
            cell.contentConfiguration = content
            let spinner = UIActivityIndicatorView(style: .medium)
            spinner.startAnimating()
            cell.accessoryView = spinner

        case .message(_, let text):
            var content = UIListContentConfiguration.cell()
            content.text = text
            content.textProperties.color = .secondaryLabel
            content.textProperties.numberOfLines = 0
            cell.contentConfiguration = content

        case .error(_, let text):
            var content = UIListContentConfiguration.subtitleCell()
            content.image = UIImage(systemName: "exclamationmark.triangle.fill")
            content.imageProperties.tintColor = .systemOrange
            content.text = text
            content.textProperties.numberOfLines = 0
            content.secondaryText = "Toca para reintentar"
            content.secondaryTextProperties.color = .tintColor
            cell.contentConfiguration = content
            cell.selectionStyle = .default
            cell.accessibilityTraits = .button
            cell.accessibilityLabel = text
            cell.accessibilityHint = "Toca para reintentar"
        }
    }

    // MARK: - UITableViewDelegate

    override func tableView(_ tableView: UITableView, shouldHighlightRowAt indexPath: IndexPath) -> Bool {
        switch dataSource?.itemIdentifier(for: indexPath) {
        case .project, .error: return true
        default: return false
        }
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        switch dataSource?.itemIdentifier(for: indexPath) {
        case .project(_, let row):
            onSelect?(row.projectID)
        case .error(let sectionID, _):
            onRetry?(sectionID)
        default:
            break
        }
    }

    // MARK: - Fuente de datos con títulos de sección

    private final class DataSource: UITableViewDiffableDataSource<String, Item> {
        var titles: [String: String] = [:]

        override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
            guard let id = sectionIdentifier(for: section) else { return nil }
            return titles[id]
        }
    }
}

/// Etiqueta tipo "píldora" para el badge de una fila (por ejemplo, las coincidencias de tecnologías).
private final class BadgeLabel: UILabel {
    private let insets = UIEdgeInsets(top: 4, left: 8, bottom: 4, right: 8)

    init(text: String, style: ProjectTableRow.BadgeStyle) {
        super.init(frame: .zero)
        self.text = text
        font = UIFont.preferredFont(forTextStyle: .caption1)
        adjustsFontForContentSizeCategory = true
        layer.cornerRadius = 10
        layer.masksToBounds = true
        let color: UIColor
        switch style {
        case .positive: color = .systemGreen
        case .warning: color = .systemOrange
        case .neutral: color = .secondaryLabel
        }
        textColor = color
        backgroundColor = color.withAlphaComponent(0.15)
        sizeToFit()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    override var intrinsicContentSize: CGSize {
        let size = super.intrinsicContentSize
        return CGSize(width: size.width + insets.left + insets.right, height: size.height + insets.top + insets.bottom)
    }

    override func sizeThatFits(_ size: CGSize) -> CGSize {
        intrinsicContentSize
    }

    override func drawText(in rect: CGRect) {
        super.drawText(in: rect.inset(by: insets))
    }
}
