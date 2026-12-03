//
//  NewProjectView.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 24/11/26.
//

import SwiftUI

/// Formulario para publicar un proyecto con su presupuesto de referencia. Se muestra en una hoja (sheet).
struct NewProjectView: View {
    @Bindable var viewModel: NewProjectViewModel
    let onCancel: () -> Void

    @FocusState private var focusedField: ProjectFormField?

    var body: some View {
        NavigationStack {
            Form {
                if let message = viewModel.errorMessage {
                    Section {
                        Label(message, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                            .font(.subheadline)
                    }
                }

                projectSection

                budgetSection
            }
            .navigationTitle("Nuevo proyecto")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar", action: onCancel)
                        .disabled(viewModel.isSaving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if viewModel.isSaving {
                        ProgressView()
                            .accessibilityLabel("Publicando proyecto")
                    } else {
                        Button("Publicar") {
                            Task { await save() }
                        }
                    }
                }
            }
            .disabled(viewModel.isSaving)
            .interactiveDismissDisabled(viewModel.isSaving)
        }
    }

    // MARK: - Secciones

    private var projectSection: some View {
        Section {
            field("Título", text: $viewModel.form.title, field: .title)
            field("Descripción: qué necesitas", text: $viewModel.form.description, field: .description, axis: .vertical)
        } header: {
            Text("Proyecto")
        } footer: {
            Text("Describe el problema y lo que esperas lograr. Los seniors verán este texto para armar sus propuestas.")
        }
    }

    private var budgetSection: some View {
        Section {
            field(
                "Presupuesto en soles (\(ProjectLimits.minimumReferenceBudget) a \(ProjectLimits.maximumReferenceBudget))",
                text: $viewModel.form.referenceBudget,
                field: .referenceBudget
            )
            .keyboardType(.numberPad)
            if !viewModel.budgetText.isEmpty {
                LabeledContent("Presupuesto de referencia") {
                    Text(viewModel.budgetText)
                        .font(.headline)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .animation(.default, value: viewModel.budgetText)
                }
            }
        } header: {
            Text("Presupuesto de referencia")
        } footer: {
            Text("Orienta a los seniors; no es el precio final. Cada senior propone su precio, sus hitos y el stack, y tú eliges la propuesta.")
        }
    }

    /// Campo de texto con su error debajo (en rojo y anunciado por VoiceOver).
    private func field(
        _ title: String,
        text: Binding<String>,
        field: ProjectFormField,
        axis: Axis = .horizontal
    ) -> some View {
        let error = viewModel.error(for: field)
        return VStack(alignment: .leading, spacing: 4) {
            TextField(title, text: text, axis: axis)
                .focused($focusedField, equals: field)
                .accessibilityHint(error ?? "")
            if let error {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .accessibilityHidden(true)
            }
        }
    }

    private func save() async {
        await viewModel.save()
        if let invalid = viewModel.firstInvalidField {
            focusedField = invalid
        }
    }
}

#if DEBUG
#Preview("Nuevo proyecto") {
    NewProjectView(
        viewModel: NewProjectViewModel(
            repository: PreviewProjectRepository(),
            accountService: .preview(),
            clientName: "Rosa Quispe Huamán",
            company: "Panadería Santa Rosita",
            onCreated: { _ in }
        ),
        onCancel: {}
    )
}
#endif
