//
//  ProposalEditorView.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 2/12/26.
//

import SwiftUI

/// Formulario de la propuesta del senior: stack, mensaje y de 1 a 5 hitos con complejidad, días y monto.
/// El precio es la suma de los montos y su reparto 60/20/20 se actualiza mientras se escribe.
/// Se muestra en una hoja (sheet).
struct ProposalEditorView: View {
    @Bindable var viewModel: ProposalEditorViewModel
    let onCancel: () -> Void

    @FocusState private var focusedField: ProjectFormField?

    var body: some View {
        NavigationStack {
            Form {
                if let reason = viewModel.lockReason {
                    Section {
                        Label(reason, systemImage: "lock.fill")
                            .foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    } footer: {
                        Text("Ya no se pueden hacer cambios. Cierra el formulario.")
                    }
                }

                if let message = viewModel.errorMessage, message != viewModel.lockReason {
                    Section {
                        Label(message, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                            .font(.subheadline)
                    }
                }

                Group {
                Section {
                    LabeledContent("Proyecto", value: viewModel.project.title)
                    LabeledContent("Presupuesto de referencia") {
                        Text(Money.soles(viewModel.project.referenceBudget))
                            .monospacedDigit()
                    }
                } footer: {
                    Text("El presupuesto del cliente es una referencia: tu precio es la suma de tus hitos.")
                }

                Section {
                    TechnologyPicker(selection: $viewModel.form.techStack, isDisabled: viewModel.isSaving)
                    errorText(for: .techStack)
                } header: {
                    Text("Stack")
                } footer: {
                    Text("De 1 a \(ProjectLimits.maximumTechnologies) tecnologías, con al menos una de iOS. Los juniors postulan según este stack.")
                }

                Section {
                    field("Cómo lo resolverías y qué hará el junior", text: $viewModel.form.message, field: .message, axis: .vertical)
                } header: {
                    Text("Mensaje para el cliente")
                }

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
                    errorText(for: .milestones)
                } footer: {
                    Text("Hasta \(ProjectLimits.maximumMilestones) hitos. Cada monto queda en custodia (simulada) hasta que se aprueba el hito.")
                }

                Section {
                    PriceBreakdownCard(breakdown: viewModel.breakdown, viewerRole: .mentor)
                    LabeledContent("Duración estimada", value: DayCount.text(viewModel.form.partialDays))
                } header: {
                    Text("Precio y reparto")
                } footer: {
                    Text("Si el cliente acepta tu propuesta, es vinculante: ya no podrás editarla ni retirarla.")
                }
                }
                .disabled(viewModel.isLocked)
            }
            .navigationTitle(viewModel.isEditing ? "Editar propuesta" : "Nueva propuesta")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(viewModel.isLocked ? "Cerrar" : "Cancelar", action: onCancel)
                        .disabled(viewModel.isSaving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if viewModel.isSaving {
                        ProgressView()
                            .accessibilityLabel("Enviando propuesta")
                    } else {
                        Button(viewModel.isEditing ? "Guardar" : "Enviar") {
                            Task { await save() }
                        }
                        .disabled(viewModel.isLocked)
                    }
                }
            }
            .disabled(viewModel.isSaving)
            .interactiveDismissDisabled(viewModel.isSaving)
            .onChange(of: viewModel.isLocked) { _, isLocked in
                if isLocked {
                    focusedField = nil
                    if let reason = viewModel.lockReason {
                        AccessibilityNotification.Announcement(reason).post()
                    }
                }
            }
            .onChange(of: viewModel.errorMessage) { _, message in
                if let message {
                    AccessibilityNotification.Announcement(message).post()
                }
            }
        }
    }

    // MARK: - Hitos

    private func milestoneSection(index: Int, id: UUID) -> some View {
        Section {
            field("Título del hito", text: milestoneBinding(id: id, \.title), field: .milestoneTitle(index))
            Picker("Complejidad", selection: complexityBinding(id: id)) {
                ForEach(MilestoneComplexity.allCases, id: \.self) { complexity in
                    Text(complexity.title).tag(complexity)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityLabel("Complejidad del hito \(index + 1)")
            field("\(ProjectLimits.minimumEstimatedDays) a \(ProjectLimits.maximumEstimatedDays)", label: "Días estimados", text: milestoneBinding(id: id, \.estimatedDays), field: .milestoneDays(index))
                .keyboardType(.numberPad)
            field("\(ProjectLimits.minimumAmount) a \(ProjectLimits.maximumAmount)", label: "Monto en soles", text: milestoneBinding(id: id, \.amount), field: .milestoneAmount(index))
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

    /// Campo de texto con su error debajo (en rojo y anunciado por VoiceOver). Con `label`, la etiqueta
    /// queda fija a la izquierda y el valor a la derecha (para los números, que solos no se entienden).
    private func field(
        _ title: String,
        label: String? = nil,
        text: Binding<String>,
        field: ProjectFormField,
        axis: Axis = .horizontal
    ) -> some View {
        let error = viewModel.error(for: field)
        return VStack(alignment: .leading, spacing: 4) {
            if let label {
                LabeledContent(label) {
                    TextField(title, text: text)
                        .multilineTextAlignment(.trailing)
                        .monospacedDigit()
                        .focused($focusedField, equals: field)
                        .accessibilityLabel(label)
                        .accessibilityHint(error ?? "")
                }
            } else {
                TextField(title, text: text, axis: axis)
                    .focused($focusedField, equals: field)
                    .accessibilityHint(error ?? "")
            }
            if let error {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .accessibilityHidden(true)
            }
        }
    }

    @ViewBuilder
    private func errorText(for field: ProjectFormField) -> some View {
        if let error = viewModel.error(for: field) {
            Text(error)
                .font(.caption)
                .foregroundStyle(.red)
        }
    }

    /// Binding a un campo de texto de un hito, buscado por id (los índices cambian al quitar hitos).
    private func milestoneBinding(id: UUID, _ keyPath: WritableKeyPath<MilestonePlanForm, String>) -> Binding<String> {
        Binding(
            get: { viewModel.form.milestones.first { $0.id == id }?[keyPath: keyPath] ?? "" },
            set: { newValue in
                guard let index = viewModel.form.milestones.firstIndex(where: { $0.id == id }) else { return }
                viewModel.form.milestones[index][keyPath: keyPath] = newValue
            }
        )
    }

    private func complexityBinding(id: UUID) -> Binding<MilestoneComplexity> {
        Binding(
            get: { viewModel.form.milestones.first { $0.id == id }?.complexity ?? .medium },
            set: { newValue in
                guard let index = viewModel.form.milestones.firstIndex(where: { $0.id == id }) else { return }
                viewModel.form.milestones[index].complexity = newValue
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
#Preview("Nueva propuesta") {
    let liveProject = LiveProjectViewModel(
        project: Project.previewProjects[2],
        repository: PreviewProjectRepository(projects: Project.previewProjects),
        viewerRole: .mentor,
        uid: "uid-vista-previa"
    )
    ProposalEditorView(
        viewModel: ProposalEditorViewModel(
            liveProject: liveProject,
            existing: nil,
            repository: PreviewProjectRepository(),
            accountService: .preview(),
            mentorName: "Carmen Rojas",
            onSaved: {}
        ),
        onCancel: {}
    )
    .task { await liveProject.load() }
}
#endif
