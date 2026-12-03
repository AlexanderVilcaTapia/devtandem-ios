//
//  EditProfileView.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 2/12/26.
//

import PhotosUI
import SwiftUI

/// Pantalla "Editar perfil". Se abre en una hoja desde la pestaña Perfil.
struct EditProfileView: View {
    @Bindable var viewModel: EditProfileViewModel
    let onClose: () -> Void

    @State private var photoItem: PhotosPickerItem?

    var body: some View {
        NavigationStack {
            Form {
                if !viewModel.errorMessages.isEmpty {
                    Section {
                        ForEach(viewModel.errorMessages, id: \.self) { message in
                            Label(message, systemImage: "exclamationmark.triangle.fill")
                                .foregroundStyle(.red)
                                .font(.subheadline)
                        }
                    }
                }

                photoSection

                Section {
                    TextField("Nombre completo", text: $viewModel.name)
                        .textContentType(.name)
                        .textInputAutocapitalization(.words)
                        .invalidMark(viewModel.isInvalid(.name))
                    LabeledContent("Correo", value: viewModel.original.email)
                    LabeledContent("Rol", value: viewModel.role.title)
                    if let inviteCode = viewModel.inviteCode {
                        LabeledContent("Código de invitación", value: inviteCode)
                    }
                } header: {
                    Text("Cuenta")
                } footer: {
                    Text("El correo, el rol y el código de invitación no se pueden cambiar. Los proyectos que ya tienes conservan el nombre con el que se crearon.")
                }

                roleSections
            }
            .navigationTitle("Editar perfil")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar", action: onClose)
                        .disabled(viewModel.isSaving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if viewModel.isSaving {
                        ProgressView()
                            .accessibilityLabel("Guardando cambios")
                    } else {
                        Button("Guardar") {
                            Task { await viewModel.save() }
                        }
                        .disabled(viewModel.isProcessingPhoto)
                    }
                }
            }
            .disabled(viewModel.isSaving)
            .interactiveDismissDisabled(viewModel.isSaving)
            .onChange(of: viewModel.didSave) { _, saved in
                if saved { onClose() }
            }
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                Task { await viewModel.loadPhoto(from: item) }
            }
            .onChange(of: viewModel.photoError) { _, message in
                if let message {
                    AccessibilityNotification.Announcement(message).post()
                }
            }
            .onChange(of: viewModel.errorMessages) { _, messages in
                if let first = messages.first {
                    AccessibilityNotification.Announcement(first).post()
                }
            }
        }
    }

    // MARK: - Foto

    private var photoSection: some View {
        // La etiqueta del PhotosPicker es un closure Sendable: recibe el texto ya calculado.
        let pickerTitle = viewModel.photoBase64 == nil ? "Elegir foto" : "Cambiar foto"
        return Section {
            HStack(spacing: 16) {
                AvatarView(name: viewModel.name, tint: viewModel.role.tint, size: 72, photoBase64: viewModel.photoBase64)
                VStack(alignment: .leading, spacing: 10) {
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        Label(pickerTitle, systemImage: "photo.on.rectangle")
                    }
                    .buttonStyle(.borderless)
                    if viewModel.photoBase64 != nil {
                        Button(role: .destructive) {
                            viewModel.removePhoto()
                            photoItem = nil
                        } label: {
                            Label("Quitar foto", systemImage: "trash")
                        }
                        .buttonStyle(.borderless)
                    }
                }
                Spacer(minLength: 0)
                if viewModel.isProcessingPhoto {
                    ProgressView()
                        .accessibilityLabel("Preparando la foto")
                }
            }
            .padding(.vertical, 4)

            if let message = viewModel.photoError {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red)
                    .font(.subheadline)
            }
        } header: {
            Text("Foto")
        } footer: {
            Text("Se guarda una miniatura de \(ProfilePhoto.maximumPixelSize) px (máximo 30 KB) en tu perfil. Los cambios se aplican al pulsar «Guardar».")
        }
    }

    // MARK: - Campos por rol

    @ViewBuilder
    private var roleSections: some View {
        switch viewModel.role {
        case .client:
            Section("Empresa") {
                TextField("Nombre de la empresa", text: $viewModel.company)
                    .textContentType(.organizationName)
                    .invalidMark(viewModel.isInvalid(.company))
                optionPicker("Rubro", selection: $viewModel.industry, invalid: viewModel.isInvalid(.industry))
                optionPicker("Tipo de proyecto", selection: $viewModel.projectType, invalid: viewModel.isInvalid(.projectType))
                optionPicker("Tamaño (opcional)", selection: $viewModel.companySize, invalid: false)
            }
        case .junior:
            Section("Perfil de junior") {
                optionPicker("Experiencia", selection: $viewModel.juniorExperience, invalid: viewModel.isInvalid(.experience))
                optionPicker("Disponibilidad (opcional)", selection: $viewModel.juniorAvailability, invalid: false)
                gitHubField
            }
            technologiesSection
        case .mentor:
            Section("Perfil de mentor") {
                optionPicker("Experiencia", selection: $viewModel.mentorExperience, invalid: viewModel.isInvalid(.experience))
                optionPicker("Revisión semanal (opcional)", selection: $viewModel.mentorAvailability, invalid: false)
                gitHubField
            }
            technologiesSection
        }
    }

    private var gitHubField: some View {
        TextField("Enlace de GitHub (https://github.com/usuario)", text: $viewModel.gitHub)
            .keyboardType(.URL)
            .textContentType(.URL)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .invalidMark(viewModel.isInvalid(.githubURL))
    }

    private var technologiesSection: some View {
        Section {
            TechnologyPicker(
                selection: $viewModel.technologies,
                maximum: FieldValidators.maximumTechnologies,
                requiresIOS: false,
                isDisabled: viewModel.isSaving
            )
            .invalidMark(viewModel.isInvalid(.technologies))
        } header: {
            Text("Tecnologías")
        } footer: {
            if viewModel.unknownTechnologies.isEmpty {
                Text("Escribe las primeras letras y toca una sugerencia.")
            } else {
                Text("Estas tecnologías no están en el banco y se quitarán al guardar: \(viewModel.unknownTechnologies.joined(separator: ", ")).")
            }
        }
    }

    /// Selector de una opción de un enum, con "Sin elegir" para los opcionales.
    private func optionPicker<Option: FormOption & Hashable>(
        _ title: String,
        selection: Binding<Option?>,
        invalid: Bool
    ) -> some View {
        Picker(title, selection: selection) {
            Text("Sin elegir").tag(Option?.none)
            ForEach(Array(Option.allCases), id: \.self) { option in
                Text(option.title).tag(Option?.some(option))
            }
        }
        .invalidMark(invalid)
    }
}

private extension View {
    /// Pinta de rojo la fila de un campo con error; el mensaje está arriba y VoiceOver avisa con la pista.
    func invalidMark(_ invalid: Bool) -> some View {
        listRowBackground(invalid ? Color.red.opacity(0.12) : nil)
            .accessibilityHint(invalid ? "Este campo tiene un error" : "")
    }
}

#if DEBUG
#Preview("Editar perfil · junior") {
    EditProfileView(
        viewModel: EditProfileViewModel(profile: .previewJunior, accountService: .preview(), onSaved: { _ in }),
        onClose: {}
    )
}

#Preview("Editar perfil · cliente") {
    EditProfileView(
        viewModel: EditProfileViewModel(profile: .previewClient, accountService: .preview(), onSaved: { _ in }),
        onClose: {}
    )
}
#endif
