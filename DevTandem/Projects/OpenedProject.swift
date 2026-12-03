//
//  OpenedProject.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 3/12/26.
//

import Foundation

/// Proyecto abierto desde una lista, para `navigationDestination(item:)`. Lleva la copia del proyecto
/// tal como estaba al tocarlo: desde ahí el detalle lo sigue en vivo por su cuenta, aunque salga de la lista.
/// Se identifica solo por el id, así los cambios del proyecto no cuentan como otra navegación.
nonisolated struct OpenedProject: Hashable, Identifiable, Sendable {
    let project: Project

    var id: String { project.id }

    static func == (lhs: OpenedProject, rhs: OpenedProject) -> Bool {
        lhs.id == rhs.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}
