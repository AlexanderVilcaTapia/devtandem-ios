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
        form.referenceBudget = " S/ 1500 "
        return form
    }

    /// Propuesta válida: los hitos ahora los propone el senior.
    private func validProposal() -> ProposalForm {
        var form = ProposalForm()
        form.techStack = ["firebase", "swiftui"]
        form.message = "  Lo armo con SwiftUI y Firebase.  "
        form.milestones = [
            MilestonePlanForm(title: " Catálogo ", complexity: .low, estimatedDays: "4", amount: "600"),
            MilestonePlanForm(title: "Pedidos", complexity: .high, estimatedDays: " 9 ", amount: "S/ 900")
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

    private func errors(_ form: ProposalForm) -> [ProjectValidationError] {
        do throws(ProjectFormValidationError) {
            _ = try ProposalValidator.validate(form)
            return []
        } catch {
            return error.errors
        }
    }

    // MARK: - Válido

    @Test("Un formulario válido se normaliza: recorta textos y lee los montos")
    func validForm_isNormalized() throws {
        let project = try ProjectValidator.validate(validForm())

        #expect(project.title == "Tienda en línea")
        #expect(project.description == "Catálogo y pedidos por WhatsApp")
        #expect(project.referenceBudget == 1_500)

        let proposal = try ProposalValidator.validate(validProposal())
        #expect(proposal.message == "Lo armo con SwiftUI y Firebase.")
        #expect(proposal.techStack == TechnologyBank.sortedIDs(["firebase", "swiftui"]))
        #expect(proposal.milestones.map(\.title) == ["Catálogo", "Pedidos"])
        #expect(proposal.milestones.map(\.complexity) == [.low, .high])
        #expect(proposal.milestones.map(\.estimatedDays) == [4, 9])
        #expect(proposal.milestones.map(\.amount) == [600, 900])
        #expect(proposal.price == 1_500)
        #expect(proposal.totalDays == 13)
    }

    @Test("El registro creado está abierto, sin senior, sin hitos y sin junior")
    func makeRecord() throws {
        let project = try ProjectValidator.validate(validForm())
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let record = project.makeRecord(clientId: "uid", clientName: "Rosa", company: "Bodega", createdAt: date)

        #expect(record.status == .open)
        #expect(record.juniorId == nil && record.juniorName == nil && record.takenAt == nil)
        #expect(record.mentorId == nil && record.price == nil && record.techStack.isEmpty)
        #expect(record.milestones.isEmpty)
        #expect(record.clientId == "uid" && record.clientName == "Rosa" && record.company == "Bodega")
        #expect(record.createdAt == date)
        #expect(record.referenceBudget == 1_500)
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
        form.referenceBudget = "\(ProjectLimits.maximumReferenceBudget)"
        _ = try ProjectValidator.validate(form)

        var proposal = validProposal()
        proposal.message = String(repeating: "m", count: ProjectLimits.maximumProposalMessageLength)
        proposal.milestones = [MilestonePlanForm(
            title: String(repeating: "c", count: ProjectLimits.maximumMilestoneTitleLength),
            estimatedDays: "\(ProjectLimits.maximumEstimatedDays)",
            amount: "\(ProjectLimits.maximumAmount)"
        )]
        _ = try ProposalValidator.validate(proposal)
    }

    @Test("El perfil sigue aceptando hasta 15 tecnologías")
    func profileTechnologiesUnchanged() throws {
        let raw = (1...15).map { "T\($0)" }.joined(separator: ",")
        #expect(try FieldValidators.validatedTechnologies(raw).count == 15)
    }

    // MARK: - Hitos de la propuesta

    @Test("Sin hitos o con más de cinco")
    func milestoneCount() {
        var form = validProposal()
        form.milestones = []
        #expect(errors(form) == [.noMilestones])

        form.milestones = (1...6).map { MilestonePlanForm(title: "H\($0)", estimatedDays: "2", amount: "100") }
        #expect(errors(form) == [.tooManyMilestones(maximum: 5)])
    }

    @Test("Errores de un hito llevan su posición y marcan su campo")
    func milestoneErrors() {
        var form = validProposal()
        form.milestones[1] = MilestonePlanForm(title: " ", estimatedDays: "0", amount: "")
        let found = errors(form)
        #expect(found == [
            .emptyMilestoneTitle(index: 1),
            .daysOutOfRange(index: 1, minimum: 1, maximum: 365),
            .emptyAmount(index: 1)
        ])
        #expect(found.map(\.field) == [.milestoneTitle(1), .milestoneDays(1), .milestoneAmount(1)])
        #expect(found.first?.errorDescription == "Hito 2: ingresa el título.")
    }

    @Test("Montos que no son soles enteros", arguments: ["12.50", "1,500", "-100", "abc", "١٠٠", "99999999999999999999999"])
    func invalidAmounts(amount: String) {
        var form = validProposal()
        form.milestones[0].amount = amount
        #expect(errors(form) == [.invalidAmount(index: 0)])
    }

    @Test("Montos fuera del rango de 50 a 20 000 soles", arguments: ["0", "49", "20001"])
    func amountsOutOfRange(amount: String) {
        var form = validProposal()
        form.milestones[0].amount = amount
        #expect(errors(form) == [.amountOutOfRange(index: 0, minimum: 50, maximum: 20_000)])
    }

    @Test("Montos válidos con espacios o el prefijo S/", arguments: [("50", 50), (" 20000 ", 20_000), ("S/120", 120), ("s/ 75", 75)])
    func validAmounts(amount: String, expected: Int) {
        #expect(ProjectValidator.parsedAmount(amount) == expected)
    }

    // MARK: - Formulario de la propuesta

    @Test("El total parcial suma solo los montos válidos y no se desborda")
    func partialTotal() {
        var form = ProposalForm()
        form.milestones = [
            MilestonePlanForm(estimatedDays: "3", amount: "100"),
            MilestonePlanForm(estimatedDays: "x", amount: "abc"),
            MilestonePlanForm(estimatedDays: "9223372036854775807", amount: "9223372036854775807"),
            MilestonePlanForm(estimatedDays: "400", amount: "9223372036854775807"),
            MilestonePlanForm(estimatedDays: "7", amount: "250")
        ]
        #expect(form.partialTotal == 350)
        #expect(form.partialDays == 10)
    }

    @Test("Se pueden agregar hitos hasta cinco y quitar mientras quede más de uno")
    func addRemoveLimits() {
        var form = ProposalForm()
        #expect(form.canAddMilestone)
        #expect(!form.canRemoveMilestone)

        form.milestones = (1...5).map { _ in MilestonePlanForm() }
        #expect(!form.canAddMilestone)
        #expect(form.canRemoveMilestone)
    }

    @Test("Todos los errores juntos, en el orden de los campos")
    func allErrorsInOrder() {
        #expect(errors(ProjectForm()) == [
            .emptyTitle,
            .emptyDescription,
            .emptyReferenceBudget
        ])
        #expect(errors(ProposalForm()) == [
            .emptyTechStack,
            .emptyMessage,
            .emptyMilestoneTitle(index: 0),
            .emptyDays(index: 0),
            .emptyAmount(index: 0)
        ])
    }
}
