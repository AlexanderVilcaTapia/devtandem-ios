//
//  NewProjectViewModelTests.swift
//  DevTandemTests
//
//  Created by Alexander Manuel Vilca Tapia on 24/11/26.
//

import Foundation
import Testing
@testable import DevTandem

@MainActor
struct NewProjectViewModelTests {

    let log = CallLog()
    let auth: FakeAuthService
    let repository = FakeProjectRepository()
    let viewModel: NewProjectViewModel
    let created: Recorder

    @MainActor
    final class Recorder {
        var ids: [String] = []
    }

    init() {
        auth = FakeAuthService(log: log)
        auth.restoredUserResult = AuthUser(uid: "uid-rosa", email: "rosa@ejemplo.com")
        let recorder = Recorder()
        created = recorder
        viewModel = NewProjectViewModel(
            repository: repository,
            accountService: AccountService(auth: auth, profiles: FakeProfileRepository(log: log)),
            clientName: "Rosa Quispe",
            company: "Panadería Santa Rosita"
        ) { recorder.ids.append($0) }
    }

    private func fillValidForm() {
        viewModel.form.title = "Tienda en línea"
        viewModel.form.description = "Catálogo y pedidos"
        viewModel.form.referenceBudget = "1500"
    }

    @Test("Formulario válido: guarda el proyecto del cliente con sus datos y avisa el id")
    func saveValid() async {
        fillValidForm()
        await viewModel.save()

        let record = repository.createdRecords.first
        #expect(repository.createdRecords.count == 1)
        #expect(record?.clientId == "uid-rosa")
        #expect(record?.clientName == "Rosa Quispe")
        #expect(record?.company == "Panadería Santa Rosita")
        #expect(record?.status == .open)
        #expect(record?.referenceBudget == 1_500)
        #expect(record?.milestones.isEmpty == true && record?.price == nil)
        #expect(created.ids == ["proyecto-nuevo"])
        #expect(viewModel.errorMessage == nil)
        #expect(!viewModel.isSaving)
    }

    @Test("Formulario inválido: marca los campos, enfoca el primero y no guarda")
    func saveInvalid() async {
        await viewModel.save()

        #expect(repository.createdRecords.isEmpty)
        #expect(viewModel.error(for: .title) == "Ingresa el título del proyecto.")
        #expect(viewModel.error(for: .referenceBudget) != nil)
        #expect(viewModel.firstInvalidField == .title)
        #expect(viewModel.errorMessage == "Revisa los 3 campos marcados.")
        #expect(created.ids.isEmpty)
    }

    @Test("Un solo error muestra su propio mensaje arriba")
    func singleErrorMessage() async {
        fillValidForm()
        viewModel.form.referenceBudget = "10"
        await viewModel.save()

        #expect(viewModel.errorMessage == "El presupuesto de referencia debe estar entre S/ 50 y S/ 100000.")
    }

    @Test("Al corregir y volver a guardar, se limpian los errores")
    func errorsClearedAfterFix() async {
        await viewModel.save()
        fillValidForm()
        await viewModel.save()

        #expect(viewModel.error(for: .title) == nil)
        #expect(viewModel.firstInvalidField == nil)
        #expect(created.ids.count == 1)
    }

    @Test("Sin uid de sesión no se guarda y se informa")
    func missingSession() async {
        auth.restoredUserResult = nil
        fillValidForm()
        await viewModel.save()

        #expect(repository.createdRecords.isEmpty)
        #expect(viewModel.errorMessage == ProjectError.sessionMissing.errorDescription)
    }

    @Test("Si falla el guardado, se informa el motivo y no se avisa creación", arguments: [
        (RemoteDataError.network, ProjectError.network),
        (RemoteDataError.timeout, ProjectError.timeout),
        (RemoteDataError.permissionDenied, ProjectError.permissionDenied)
    ])
    func saveFails(remote: RemoteDataError, expected: ProjectError) async {
        repository.createResult = .failure(remote)
        fillValidForm()
        await viewModel.save()

        #expect(viewModel.errorMessage == expected.errorDescription)
        #expect(created.ids.isEmpty)
        #expect(!viewModel.isSaving)
    }

    @Test("El presupuesto en vivo se muestra en soles solo cuando es válido")
    func totalText() {
        viewModel.form.referenceBudget = "1500"
        #expect(viewModel.budgetText.contains("S/"))
        #expect(viewModel.budgetText.contains("500"))

        viewModel.form.referenceBudget = "10"
        #expect(viewModel.budgetText.isEmpty)
    }
}
