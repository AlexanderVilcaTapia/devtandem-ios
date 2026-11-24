//
//  ProjectValidatorTests.swift
//  DevTandemTests
//
//  Created by Alexander Manuel Vilca Tapia on 24/11/26.
//

import Foundation
import Testing
@testable import DevTandem

struct ProjectValidatorTests {

    private func validForm() -> ProjectForm {
        var form = ProjectForm()
        form.title = "  Tienda en línea  "
        form.description = " Catálogo y pedidos por WhatsApp "
        form.technologies = "Swift, Firebase, swift"
        form.milestones = [
            MilestoneForm(title: " Catálogo ", description: "", amount: "600"),
            MilestoneForm(title: "Pedidos", description: " Carrito ", amount: "S/ 900")
        ]
        return form
    }

    private func errors(_ form: ProjectForm) -> [ProjectValidationError] {
        do throws(ProjectFormValidationError) {
            _ = try ProjectValidator.validate(form)
            return []
        } catch {
            return error.errors
        }
    }

    // MARK: - Válido

    @Test("Un formulario válido se normaliza: recorta textos, quita tecnologías repetidas y lee los montos")
    func validForm_isNormalized() throws {
        let project = try ProjectValidator.validate(validForm())

        #expect(project.title == "Tienda en línea")
        #expect(project.description == "Catálogo y pedidos por WhatsApp")
        #expect(project.technologies == ["Swift", "Firebase"])
        #expect(project.milestones.map(\.title) == ["Catálogo", "Pedidos"])
        #expect(project.milestones.map(\.description) == ["", "Carrito"])
        #expect(project.milestones.map(\.amount) == [600, 900])
        #expect(project.totalAmount == 1_500)
    }

    @Test("El registro creado está abierto, sin junior y con todos los hitos en custodia")
    func makeRecord() throws {
        let project = try ProjectValidator.validate(validForm())
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let record = project.makeRecord(clientId: "uid", clientName: "Rosa", company: "Bodega", createdAt: date)

        #expect(record.status == .open)
        #expect(record.juniorId == nil && record.juniorName == nil && record.takenAt == nil)
        #expect(record.milestones.allSatisfy { $0.status == .funded })
        #expect(record.clientId == "uid" && record.clientName == "Rosa" && record.company == "Bodega")
        #expect(record.createdAt == date)
        #expect(record.totalAmount == 1_500)
    }

    // MARK: - Proyecto

    @Test("Título y descripción vacíos o demasiado largos")
    func titleAndDescription() {
        var form = validForm()
        form.title = "   "
        form.description = ""
        #expect(errors(form) == [.emptyTitle, .emptyDescription])

        form.title = String(repeating: "a", count: ProjectLimits.maximumTitleLength + 1)
        form.description = String(repeating: "b", count: ProjectLimits.maximumDescriptionLength + 1)
        #expect(errors(form) == [
            .titleTooLong(maximum: ProjectLimits.maximumTitleLength),
            .descriptionTooLong(maximum: ProjectLimits.maximumDescriptionLength)
        ])
    }

    @Test("Los límites exactos se aceptan")
    func exactLimitsAccepted() throws {
        var form = validForm()
        form.title = String(repeating: "a", count: ProjectLimits.maximumTitleLength)
        form.description = String(repeating: "b", count: ProjectLimits.maximumDescriptionLength)
        form.milestones = [MilestoneForm(
            title: String(repeating: "c", count: ProjectLimits.maximumMilestoneTitleLength),
            description: String(repeating: "d", count: ProjectLimits.maximumMilestoneDescriptionLength),
            amount: "\(ProjectLimits.maximumAmount)"
        )]
        _ = try ProjectValidator.validate(form)
    }

    @Test("Tecnologías: vacías o más de 10 en un proyecto")
    func technologies() {
        var form = validForm()
        form.technologies = " , "
        #expect(errors(form) == [.technologies(.emptyTechnologies)])

        form.technologies = (1...11).map { "T\($0)" }.joined(separator: ",")
        #expect(errors(form) == [.technologies(.tooManyTechnologies(maximum: 10))])
    }

    @Test("El perfil sigue aceptando hasta 15 tecnologías")
    func profileTechnologiesUnchanged() throws {
        let raw = (1...15).map { "T\($0)" }.joined(separator: ",")
        #expect(try FieldValidators.validatedTechnologies(raw).count == 15)
    }

    // MARK: - Hitos

    @Test("Sin hitos o con más de cinco")
    func milestoneCount() {
        var form = validForm()
        form.milestones = []
        #expect(errors(form) == [.noMilestones])

        form.milestones = (1...6).map { MilestoneForm(title: "H\($0)", amount: "100") }
        #expect(errors(form) == [.tooManyMilestones(maximum: 5)])
    }

    @Test("Errores de un hito llevan su posición y marcan su campo")
    func milestoneErrors() {
        var form = validForm()
        form.milestones[1] = MilestoneForm(
            title: " ",
            description: String(repeating: "x", count: ProjectLimits.maximumMilestoneDescriptionLength + 1),
            amount: ""
        )
        let found = errors(form)
        #expect(found == [
            .emptyMilestoneTitle(index: 1),
            .milestoneDescriptionTooLong(index: 1, maximum: ProjectLimits.maximumMilestoneDescriptionLength),
            .emptyAmount(index: 1)
        ])
        #expect(found.map(\.field) == [.milestoneTitle(1), .milestoneDescription(1), .milestoneAmount(1)])
        #expect(found.first?.errorDescription == "Hito 2: ingresa el título.")
    }

    @Test("Montos que no son soles enteros", arguments: ["12.50", "1,500", "-100", "abc", "١٠٠", "99999999999999999999999"])
    func invalidAmounts(amount: String) {
        var form = validForm()
        form.milestones[0].amount = amount
        #expect(errors(form) == [.invalidAmount(index: 0)])
    }

    @Test("Montos fuera del rango de 50 a 20 000 soles", arguments: ["0", "49", "20001"])
    func amountsOutOfRange(amount: String) {
        var form = validForm()
        form.milestones[0].amount = amount
        #expect(errors(form) == [.amountOutOfRange(index: 0, minimum: 50, maximum: 20_000)])
    }

    @Test("Montos válidos con espacios o el prefijo S/", arguments: [("50", 50), (" 20000 ", 20_000), ("S/120", 120), ("s/ 75", 75)])
    func validAmounts(amount: String, expected: Int) {
        #expect(ProjectValidator.parsedAmount(amount) == expected)
    }

    // MARK: - Formulario

    @Test("El total parcial suma solo los montos válidos y no se desborda")
    func partialTotal() {
        var form = ProjectForm()
        form.milestones = [
            MilestoneForm(amount: "100"),
            MilestoneForm(amount: "abc"),
            MilestoneForm(amount: "9223372036854775807"),
            MilestoneForm(amount: "9223372036854775807"),
            MilestoneForm(amount: "250")
        ]
        #expect(form.partialTotal == 350)
    }

    @Test("Se pueden agregar hitos hasta cinco y quitar mientras quede más de uno")
    func addRemoveLimits() {
        var form = ProjectForm()
        #expect(form.canAddMilestone)
        #expect(!form.canRemoveMilestone)

        form.milestones = (1...5).map { _ in MilestoneForm() }
        #expect(!form.canAddMilestone)
        #expect(form.canRemoveMilestone)
    }

    @Test("Todos los errores juntos, en el orden de los campos")
    func allErrorsInOrder() {
        let form = ProjectForm()
        #expect(errors(form) == [
            .emptyTitle,
            .emptyDescription,
            .technologies(.emptyTechnologies),
            .emptyMilestoneTitle(index: 0),
            .emptyAmount(index: 0)
        ])
    }
}
