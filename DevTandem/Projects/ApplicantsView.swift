//
//  ApplicantsView.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 2/12/26.
//

import SwiftUI

/// Sección "Postulantes" del detalle del proyecto para el senior asignado: primero los que comparten
/// más tecnologías. Cada fila abre el detalle del postulante, donde está "Elegir".
struct ApplicantsSection: View {
    let viewModel: ApplicantsViewModel

    var body: some View {
        if let name = viewModel.chosenName {
            Section {
                Label("Elegiste a \(name). El proyecto ya está en curso.", systemImage: "checkmark.seal.fill")
                    .foregroundStyle(Color.brandGreen)
            }
        }

        Section {
            switch viewModel.state {
            case .loading:
                ProgressView("Cargando postulantes…")
            case .failed(let error):
                Label(error.errorDescription ?? "No se pudieron cargar los postulantes.", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                Button("Reintentar") {
                    viewModel.retry()
                }
            case .loaded(let applications) where applications.isEmpty:
                Text("Aún no hay postulantes. Los juniors con tecnologías en común verán el proyecto en «Para ti».")
                    .foregroundStyle(.secondary)
            case .loaded(let applications):
                ForEach(applications) { application in
                    NavigationLink {
                        ApplicantDetailView(application: application, viewModel: viewModel)
                    } label: {
                        ApplicantRow(
                            application: application,
                            matches: viewModel.matches(for: application).count,
                            isChosen: viewModel.chosenJuniorID == application.juniorId
                        )
                    }
                }
            }
        } header: {
            Text("Postulantes")
        } footer: {
            if let reason = viewModel.lockReason {
                Label(reason, systemImage: "lock.fill")
            } else if viewModel.chosenName != nil {
                Text("Los demás postulantes ya no se pueden elegir.")
            } else {
                Text("Ordenados por tecnologías en común con el stack. Al elegir a uno, el proyecto empieza.")
            }
        }
    }
}

/// Fila de un postulante: nombre, experiencia, coincidencias con el stack y si es el elegido.
private struct ApplicantRow: View {
    let application: Application
    let matches: Int
    let isChosen: Bool

    var body: some View {
        HStack(spacing: 12) {
            AvatarView(name: application.juniorName, tint: UserRole.junior.tint, size: 36, photoBase64: nil, font: .footnote.weight(.bold))
            VStack(alignment: .leading, spacing: 2) {
                Text(application.juniorName)
                    .font(.body.weight(.medium))
                Text(application.snapshot.experience.title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if isChosen {
                    Label("Elegido", systemImage: "checkmark.seal.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.brandGreen)
                }
            }
            Spacer()
            Text(JuniorProjectsView.matchesText(matches))
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .foregroundStyle(matches > 0 ? Color.brandGreen : .orange)
                .background((matches > 0 ? Color.brandGreen : .orange).opacity(0.15), in: Capsule())
        }
        .accessibilityElement(children: .combine)
    }
}

/// Detalle de un postulante: su perfil al postular, el mensaje y "Elegir".
struct ApplicantDetailView: View {
    let application: Application
    let viewModel: ApplicantsViewModel

    var body: some View {
        List {
            Section {
                HStack(spacing: 14) {
                    AvatarView(name: application.juniorName, tint: UserRole.junior.tint, size: 56, photoBase64: nil)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(application.juniorName)
                            .font(.title3.weight(.bold))
                        Text(application.snapshot.experience.title)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
                .accessibilityElement(children: .combine)
                GitHubLink(urlString: application.snapshot.github)
                NavigationLink {
                    GitHubReposView(profileURL: application.snapshot.github)
                } label: {
                    Label("Repositorios públicos", systemImage: "books.vertical")
                }
            } footer: {
                Text("Los repositorios se consultan en GitHub al abrirlos (máximo 60 consultas por hora sin cuenta).")
            }

            if let message = application.message {
                Section("Mensaje") {
                    Text(message)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Section {
                let matches = viewModel.matches(for: application)
                if matches.isEmpty {
                    Text("Ninguna en común")
                        .foregroundStyle(.secondary)
                } else {
                    TagCloud(tags: matches.map(\.name), tint: Color.brandGreen)
                        .padding(.vertical, 4)
                }
                let others = TechnologyBank.displayNames(
                    application.snapshot.technologies.filter { id in !matches.contains { $0.id == id } }
                )
                if !others.isEmpty {
                    TagCloud(tags: others, tint: .gray)
                        .padding(.vertical, 4)
                }
            } header: {
                Text("Tecnologías")
            } footer: {
                Text("Las verdes coinciden con el stack del proyecto; las grises, no.")
            }

            if let message = viewModel.errorMessage {
                Section {
                    Label(message, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                        .font(.subheadline)
                }
            }

            if let name = viewModel.chosenName {
                Section {
                    if viewModel.chosenJuniorID == application.juniorId {
                        Label("Elegiste a \(name).", systemImage: "checkmark.seal.fill")
                            .foregroundStyle(Color.brandGreen)
                    } else {
                        Label("El proyecto ya tiene junior: \(name).", systemImage: "person.crop.circle.badge.xmark")
                            .foregroundStyle(.secondary)
                    }
                }
            } else {
                Section {
                    Button {
                        viewModel.requestSelection(of: application)
                    } label: {
                        HStack {
                            Label("Elegir a \(application.juniorName)", systemImage: "person.crop.circle.badge.checkmark")
                            Spacer()
                            if viewModel.selectingJuniorID == application.juniorId {
                                ProgressView()
                                    .accessibilityLabel("Eligiendo junior")
                            }
                        }
                    }
                    .disabled(!viewModel.canSelect)
                } footer: {
                    if let reason = viewModel.lockReason {
                        Label(reason, systemImage: "lock.fill")
                    } else {
                        Text("Al elegirlo, el proyecto pasa a «En curso» y los demás postulantes ya no se pueden elegir.")
                    }
                }
            }
        }
        .navigationTitle("Postulante")
        .navigationBarTitleDisplayMode(.inline)
        .followingLiveProject(viewModel.liveProject)
        .onChange(of: viewModel.canSelect) { _, _ in
            viewModel.stateChanged()
        }
        .confirmationDialog(
            "¿Elegir a \(application.juniorName)?",
            isPresented: Binding(
                get: { viewModel.pendingSelection?.id == application.id },
                set: { if !$0 { viewModel.pendingSelection = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Elegir") {
                Task { await viewModel.select(application) }
            }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("Será el junior del proyecto y empezará con el primer hito. No se puede deshacer.")
        }
        .onChange(of: viewModel.errorMessage) { _, message in
            if let message {
                AccessibilityNotification.Announcement(message).post()
            }
        }
    }
}
