//
//  EditProfileViewModel.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 2/12/26.
//

import Foundation
import Observation
import PhotosUI
import SwiftUI

/// Estado de "Editar perfil": nombre y campos del rol. Correo, rol, fecha de alta y código de
/// invitación no se editan. Valida con las mismas reglas del registro (`FormValidator`).
@MainActor
@Observable
final class EditProfileViewModel: Identifiable {
    // Comunes
    var name: String

    // Cliente
    var company = ""
    var industry: ClientIndustry?
    var projectType: ProjectType?
    var companySize: CompanySize?

    // Junior y mentor
    var juniorExperience: JuniorExperience?
    var juniorAvailability: WeeklyAvailability?
    var mentorExperience: MentorExperience?
    var mentorAvailability: ReviewAvailability?
    /// Ids del banco elegidos con el `TechnologyPicker`.
    var technologies: [String] = []
    var gitHub = ""

    /// Foto que se guardará (JPEG en base64), o nil para quitarla.
    private(set) var photoBase64: String?
    private(set) var isProcessingPhoto = false
    private(set) var photoError: String?

    private(set) var isSaving = false
    /// Mensajes de validación o del servidor, en español.
    private(set) var errorMessages: [String] = []
    private(set) var invalidFields: Set<FormField> = []
    private(set) var didSave = false

    /// Perfil tal como estaba al abrir la pantalla.
    let original: UserProfile
    /// Tecnologías de un perfil antiguo (texto libre) que no están en el banco: se quitan al guardar.
    let unknownTechnologies: [String]

    @ObservationIgnored private let accountService: AccountService
    @ObservationIgnored private let onSaved: (UserProfile) -> Void

    init(profile: UserProfile, accountService: AccountService, onSaved: @escaping (UserProfile) -> Void) {
        original = profile
        self.accountService = accountService
        self.onSaved = onSaved
        name = profile.name
        photoBase64 = profile.photoBase64

        var storedTechnologies: [String] = []
        switch profile.details {
        case .client(let client):
            company = client.company
            industry = client.industry
            projectType = client.projectType
            companySize = client.companySize
        case .junior(let junior):
            juniorExperience = junior.experience
            juniorAvailability = junior.availability
            gitHub = junior.githubURL
            storedTechnologies = junior.technologies
        case .mentor(let mentor):
            mentorExperience = mentor.experience
            mentorAvailability = mentor.availability
            gitHub = mentor.githubURL
            storedTechnologies = mentor.technologies
        }
        technologies = TechnologyBank.sortedIDs(storedTechnologies.compactMap { TechnologyBank.resolve($0)?.id })
        unknownTechnologies = storedTechnologies.filter { TechnologyBank.resolve($0) == nil }
    }

    var role: UserRole { original.role }

    var inviteCode: String? {
        if case .mentor(let mentor) = original.details { return mentor.inviteCode }
        return nil
    }

    func isInvalid(_ field: FormField) -> Bool {
        invalidFields.contains(field)
    }

    // MARK: - Foto

    /// Carga la foto elegida, la reduce y la comprime fuera del hilo principal.
    func loadPhoto(from item: PhotosPickerItem) async {
        isProcessingPhoto = true
        photoError = nil
        defer { isProcessingPhoto = false }

        let data: Data
        do {
            guard let loaded = try await item.loadTransferable(type: Data.self) else {
                photoError = ProfilePhotoError.loadFailed.errorDescription
                return
            }
            data = loaded
        } catch {
            photoError = ProfilePhotoError.loadFailed.errorDescription
            return
        }

        let result = await Task.detached(priority: .userInitiated) { () -> Result<String, ProfilePhotoError> in
            do {
                return .success(try ProfilePhotoEncoder.makeThumbnailBase64(from: data))
            } catch let error as ProfilePhotoError {
                return .failure(error)
            } catch {
                return .failure(.unreadableImage)
            }
        }.value

        switch result {
        case .success(let base64):
            photoBase64 = base64
        case .failure(let error):
            photoError = error.errorDescription
        }
    }

    func removePhoto() {
        photoBase64 = nil
        photoError = nil
    }

    // MARK: - Guardar

    /// Valida y guarda. Si no hubo cambios, solo cierra.
    func save() async {
        guard !isSaving, !isProcessingPhoto else { return }
        errorMessages = []
        invalidFields = []

        let updated: UserProfile
        do throws(FormValidationError) {
            let validated = try FormValidator.validateProfileEdit(makeForm(), original: original)
            updated = UserProfile(
                name: validated.name,
                email: validated.email,
                createdAt: validated.createdAt,
                details: validated.details,
                photoBase64: photoBase64
            )
        } catch {
            errorMessages = error.errors.compactMap(\.errorDescription)
            invalidFields = Set(error.fields)
            return
        }

        guard updated != original else {
            didSave = true
            return
        }

        isSaving = true
        defer { isSaving = false }
        do throws(AccountError) {
            let saved = try await accountService.updateProfile(updated)
            onSaved(saved)
            didSave = true
        } catch {
            errorMessages = [error.errorDescription ?? "No se pudieron guardar los cambios. Intenta de nuevo."]
        }
    }

    /// Formulario del registro con los valores editados, para reutilizar sus validadores.
    private func makeForm() -> RegistrationForm {
        var form = RegistrationForm()
        form.name = name
        form.role = role
        // Nombres del banco separados por comas: el validador los vuelve a convertir en ids.
        let technologyText = technologies
            .compactMap { TechnologyBank.technology(id: $0)?.name }
            .joined(separator: ", ")
        switch role {
        case .client:
            form.company = company
            form.industry = industry
            form.projectType = projectType
            form.companySize = companySize
        case .junior:
            form.juniorExperience = juniorExperience
            form.juniorTechnologies = technologyText
            form.juniorGitHub = gitHub
            form.juniorAvailability = juniorAvailability
        case .mentor:
            form.mentorExperience = mentorExperience
            form.mentorTechnologies = technologyText
            form.mentorGitHub = gitHub
            form.mentorAvailability = mentorAvailability
        }
        return form
    }
}
