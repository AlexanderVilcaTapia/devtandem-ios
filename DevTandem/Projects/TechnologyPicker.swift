//
//  TechnologyPicker.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 2/12/26.
//

import SwiftUI

/// Selector de tecnologías del banco: campo de búsqueda por prefijo, sugerencias y chips quitables.
/// Solo permite elegir tecnologías del banco (no acepta texto libre).
/// Funciona dentro de un `Form`: cada botón usa el estilo `borderless` para que una fila
/// con varios botones no los active todos a la vez.
struct TechnologyPicker: View {
    /// Ids elegidos, en el orden del banco.
    @Binding var selection: [String]
    var maximum: Int = ProjectLimits.maximumTechnologies
    /// El stack de un proyecto exige al menos una tecnología de iOS; el perfil, no.
    var requiresIOS = true
    var isDisabled = false

    @State private var query = ""

    private static let maximumSuggestions = 6

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var suggestions: [Technology] {
        Array(
            TechnologyBank.search(prefix: trimmedQuery)
                .filter { !selection.contains($0.id) }
                .prefix(Self.maximumSuggestions)
        )
    }

    private var isFull: Bool { selection.count >= maximum }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("Busca una tecnología (por ejemplo, «sw»)", text: $query)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .disabled(isDisabled || isFull)

            if isFull {
                Text("Llegaste al máximo de \(maximum) tecnologías. Quita una para agregar otra.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else if !trimmedQuery.isEmpty {
                if suggestions.isEmpty {
                    Label("No está en el banco de tecnologías de DevTándem.", systemImage: "questionmark.circle")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    FlowLayout(spacing: 8) {
                        ForEach(suggestions) { technology in
                            Button {
                                add(technology)
                            } label: {
                                // HStack propio en vez de Label + .bordered: dentro de un Form,
                                // ese estilo no se medía bien en el FlowLayout y ocultaba el nombre.
                                HStack(spacing: 4) {
                                    Image(systemName: "plus")
                                        .accessibilityHidden(true)
                                    Text(technology.name)
                                }
                                .font(.subheadline.weight(.medium))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .overlay(Capsule().strokeBorder(Color.accentColor.opacity(0.6)))
                                .fixedSize()
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Agregar \(technology.name)")
                        }
                    }
                    .buttonStyle(.borderless)
                }
            }

            if selection.isEmpty {
                Text("Aún no eliges tecnologías.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                FlowLayout(spacing: 8) {
                    ForEach(selectedTechnologies) { technology in
                        chip(technology)
                    }
                }
            }

            Text(requiresIOS ? "\(selection.count) de \(maximum) · al menos una de iOS" : "\(selection.count) de \(maximum)")
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .padding(.vertical, 4)
        .animation(.default, value: selection)
    }

    private var selectedTechnologies: [Technology] {
        selection.compactMap(TechnologyBank.technology(id:))
    }

    private func chip(_ technology: Technology) -> some View {
        Button {
            remove(technology)
        } label: {
            HStack(spacing: 4) {
                if technology.isIOS {
                    Image(systemName: "apple.logo")
                        .accessibilityHidden(true)
                }
                Text(technology.name)
                Image(systemName: "xmark.circle.fill")
                    .accessibilityHidden(true)
            }
            .font(.subheadline.weight(.medium))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Capsule().fill(Color.accentColor.opacity(0.15)))
            .fixedSize()
        }
        .buttonStyle(.borderless)
        .disabled(isDisabled)
        .accessibilityLabel("Quitar \(technology.name)")
    }

    private func add(_ technology: Technology) {
        guard !isDisabled, !isFull, !selection.contains(technology.id) else { return }
        selection = TechnologyBank.sortedIDs(selection + [technology.id])
        query = ""
    }

    private func remove(_ technology: Technology) {
        guard !isDisabled else { return }
        selection.removeAll { $0 == technology.id }
    }
}

#if DEBUG
private struct TechnologyPickerPreview: View {
    @State private var selection = ["swift", "firebase"]

    var body: some View {
        Form {
            Section("Stack del proyecto") {
                TechnologyPicker(selection: $selection)
            }
        }
    }
}

#Preview("Selector de tecnologías") {
    TechnologyPickerPreview()
}
#endif
