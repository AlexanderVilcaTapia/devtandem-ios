//
//  NewProjectView.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 24/11/26.
//

import SwiftUI

/// Formulario para publicar un proyecto con 1 a 5 hitos. Se muestra en una hoja (sheet).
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

                ForEach(Array(viewModel.form.milestones.enumerated()), id: \.element.id) { index, milestone in
                    milestoneSection(index: index, id: milestone.id)
                }

                Section {
                    Button {
                        viewModel.addMilestone()
                    } label: {
                        Label("Agregar hito", systemImage: "plus.circle.fill")
                    }
                    .disabled(!viewModel.form.canAddMilestone || viewModel.isSaving)
                } footer: {
                    Text("Hasta \(ProjectLimits.maximumMilestones) hitos. Cada monto queda en custodia (simulada) hasta que se apruebe el hito.")
                }

                Section {
                    LabeledContent("Total del proyecto") {
                        Text(viewModel.totalText)
                            .font(.headline)
                            .monospacedDigit()
                            .contentTransition(.numericText())
                            .animation(.default, value: viewModel.form.partialTotal)
                    }
                }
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
            field("Tecnologías (Swift, Firebase…)", text: $viewModel.form.technologies, field: .technologies)
                .textInputAutocapitalization(.never)
        } header: {
            Text("Proyecto")
        } footer: {
            Text("Separa las tecnologías con comas (hasta \(ProjectLimits.maximumTechnologies)). Ayudan a que te encuentren los juniors.")
        }
    }

    private func milestoneSection(index: Int, id: UUID) -> some View {
        Section {
            field("Título del hito", text: milestoneBinding(id: id, \.title), field: .milestoneTitle(index))
            field("Descripción (opcional)", text: milestoneBinding(id: id, \.description), field: .milestoneDescription(index), axis: .vertical)
            field("Monto en soles (\(ProjectLimits.minimumAmount) a \(ProjectLimits.maximumAmount))", text: milestoneBinding(id: id, \.amount), field: .milestoneAmount(index))
                .keyboardType(.numberPad)
        } header: {
            HStack {
                Text("Hito \(index + 1)")
                Spacer()
                if viewModel.form.canRemoveMilestone {
                    Button(role: .destructive) {
                        viewModel.removeMilestone(id: id)
                    } label: {
                        Label("Quitar", systemImage: "minus.circle")
                            .font(.caption)
                    }
                    .accessibilityLabel("Quitar hito \(index + 1)")
                }
            }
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

    /// Binding a un campo de un hito, buscado por id (los índices cambian al quitar hitos).
    private func milestoneBinding(id: UUID, _ keyPath: WritableKeyPath<MilestoneForm, String>) -> Binding<String> {
        Binding(
            get: { viewModel.form.milestones.first { $0.id == id }?[keyPath: keyPath] ?? "" },
            set: { newValue in
                guard let index = viewModel.form.milestones.firstIndex(where: { $0.id == id }) else { return }
                viewModel.form.milestones[index][keyPath: keyPath] = newValue
            }
        )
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
