//
//  TechnologySelectionView.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 2/12/26.
//

import SwiftUI

/// Hoja para elegir las tecnologías del perfil con búsqueda predictiva ("jav" → Java, JavaScript).
/// Solo deja elegir tecnologías del banco. Se usa desde el registro (UIKit) con `UIHostingController`.
struct TechnologySelectionView: View {
    let title: String
    let maximum: Int
    let onDone: ([String]) -> Void
    let onCancel: () -> Void

    @State private var selection: [String]

    init(
        title: String = "Tus tecnologías",
        initialSelection: [String],
        maximum: Int = FieldValidators.maximumTechnologies,
        onDone: @escaping ([String]) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.title = title
        self.maximum = maximum
        self.onDone = onDone
        self.onCancel = onCancel
        _selection = State(initialValue: TechnologyBank.sortedIDs(initialSelection))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TechnologyPicker(selection: $selection, maximum: maximum, requiresIOS: false)
                } footer: {
                    Text("Escribe las primeras letras y toca una sugerencia: con «jav» aparecen Java y JavaScript. Para quitar una, tócala.")
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar", action: onCancel)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Listo") {
                        onDone(selection)
                    }
                    .accessibilityHint("Guarda las tecnologías elegidas")
                }
            }
        }
    }
}

#if DEBUG
#Preview("Tecnologías del perfil") {
    TechnologySelectionView(initialSelection: ["swift", "firebase"], onDone: { _ in }, onCancel: {})
}
#endif
