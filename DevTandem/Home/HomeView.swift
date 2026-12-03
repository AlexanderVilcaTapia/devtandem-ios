//
//  HomeView.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 24/11/26.
//

import SwiftUI

/// Pantalla principal después del login: pestaña "Inicio" con el panel del rol, "Proyectos"
/// (mentor y junior) y "Perfil".
struct HomeView: View {
    let viewModel: HomeViewModel

    var body: some View {
        TabView {
            NavigationStack {
                dashboard
                    .navigationTitle("Inicio")
                    .navigationBarTitleDisplayMode(.inline)
            }
            .tabItem {
                Label("Inicio", systemImage: "house.fill")
            }

            projectsTab

            NavigationStack {
                ProfileView(viewModel: viewModel)
                    .navigationTitle("Perfil")
            }
            .tabItem {
                Label("Perfil", systemImage: "person.crop.circle")
            }
        }
        .tint(viewModel.profile.role.tint)
        .environment(\.viewerIdentity, ViewerIdentity(
            uid: viewModel.accountService.currentUserID,
            photoBase64: viewModel.profile.photoBase64
        ))
    }

    /// Pestaña "Proyectos": el senior propone en los abiertos y elige junior en los suyos;
    /// el junior postula a los que tienen senior asignado.
    /// El cliente ve los suyos en el Inicio.
    @ViewBuilder
    private var projectsTab: some View {
        switch viewModel.profile.details {
        case .mentor:
            NavigationStack {
                MentorProjectsView(
                    repository: viewModel.projectRepository,
                    accountService: viewModel.accountService,
                    mentorName: viewModel.profile.name
                )
            }
            .tabItem {
                Label("Proyectos", systemImage: "tray.full.fill")
            }
        case .junior(let junior):
            NavigationStack {
                JuniorProjectsView(
                    repository: viewModel.projectRepository,
                    accountService: viewModel.accountService,
                    juniorName: viewModel.profile.name,
                    junior: junior
                )
            }
            .tabItem {
                Label("Proyectos", systemImage: "tray.full.fill")
            }
        case .client:
            EmptyView()
        }
    }

    @ViewBuilder
    private var dashboard: some View {
        switch viewModel.profile.details {
        case .client(let client):
            ClientDashboardView(
                name: viewModel.profile.name,
                client: client,
                repository: viewModel.projectRepository,
                accountService: viewModel.accountService
            )
        case .junior(let junior):
            JuniorDashboardView(
                name: viewModel.profile.name,
                junior: junior,
                repository: viewModel.projectRepository,
                accountService: viewModel.accountService
            )
        case .mentor(let mentor):
            MentorDashboardView(
                name: viewModel.profile.name,
                mentor: mentor,
                repository: viewModel.projectRepository,
                accountService: viewModel.accountService
            )
        }
    }
}

#if DEBUG
private extension HomeView {
    static func preview(_ profile: UserProfile) -> HomeView {
        HomeView(viewModel: HomeViewModel(
            profile: profile,
            accountService: .preview(),
            projectRepository: PreviewProjectRepository(projects: Project.previewProjects),
            onSignedOut: {}
        ))
    }
}

#Preview("Inicio · cliente") {
    HomeView.preview(.previewClient)
}

#Preview("Inicio · junior") {
    HomeView.preview(.previewJunior)
}

#Preview("Inicio · mentor") {
    HomeView.preview(.previewMentor)
}

#Preview("Inicio · mentor · oscuro") {
    HomeView.preview(.previewMentor)
        .preferredColorScheme(.dark)
}
#endif
