//
//  GitHubReposView.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 2/12/26.
//

import SwiftUI

/// Repositorios públicos de un perfil de GitHub (API REST). Cada fila abre el repositorio en el navegador.
struct GitHubReposView: View {
    @State private var viewModel: GitHubReposViewModel
    @Environment(\.openURL) private var openURL

    init(profileURL: String, service: GitHubService = RESTGitHubService()) {
        _viewModel = State(initialValue: GitHubReposViewModel(profileURL: profileURL, service: service))
    }

    var body: some View {
        List {
            switch viewModel.state {
            case .loading:
                Section {
                    HStack {
                        Spacer()
                        ProgressView("Consultando GitHub…")
                        Spacer()
                    }
                    .padding(.vertical, 24)
                }
            case .failed(let error):
                Section {
                    ContentUnavailableView {
                        Label("No se pudieron cargar los repositorios", systemImage: "exclamationmark.triangle")
                    } description: {
                        Text(error.errorDescription ?? "Inténtalo de nuevo.")
                    } actions: {
                        if error.isRetryable {
                            Button("Reintentar") {
                                viewModel.retry()
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    }
                }
            case .loaded(let repositories) where repositories.isEmpty:
                Section {
                    ContentUnavailableView(
                        "Sin repositorios públicos",
                        systemImage: "tray",
                        description: Text("\(viewModel.username) todavía no tiene repositorios públicos en GitHub.")
                    )
                }
            case .loaded(let repositories):
                Section {
                    ForEach(repositories) { repository in
                        Button {
                            openURL(repository.htmlUrl)
                        } label: {
                            GitHubRepositoryRow(repository: repository)
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Abre el repositorio en el navegador")
                    }
                } header: {
                    Text("Actualizados recientemente")
                } footer: {
                    Text("Datos públicos de la API REST de GitHub. Se muestran hasta 10 repositorios.")
                }
            }
        }
        .navigationTitle(viewModel.username)
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await viewModel.load() }
        .task(id: viewModel.reloadToken) { await viewModel.load() }
        .animation(.default, value: viewModel.state)
    }
}

/// Fila de un repositorio: nombre, descripción, lenguaje, estrellas y última actualización.
private struct GitHubRepositoryRow: View {
    let repository: GitHubRepository

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "book.closed")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                Text(repository.name)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.accent)
                if repository.fork {
                    Text("Fork")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.secondary.opacity(0.15), in: Capsule())
                }
                Spacer()
                Image(systemName: "arrow.up.right.square")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            if let description = repository.description, !description.isEmpty {
                Text(description)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
            }
            HStack(spacing: 14) {
                if let language = repository.language {
                    Label(language, systemImage: "chevron.left.forwardslash.chevron.right")
                }
                Label("\(repository.stargazersCount)", systemImage: "star")
                    .accessibilityLabel("\(repository.stargazersCount) estrellas")
                if let updatedAt = repository.updatedAt {
                    Text("Actualizado \(updatedAt.formatted(.relative(presentation: .named).locale(Locale(identifier: "es_PE"))))")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .labelStyle(.titleAndIcon)
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

#if DEBUG
/// Servicio falso para los #Preview: no usa la red.
private struct PreviewGitHubService: GitHubService {
    let result: Result<[GitHubRepository], GitHubError>

    func repositories(forProfileURL profileURL: String, limit: Int) async throws(GitHubError) -> [GitHubRepository] {
        switch result {
        case .success(let repositories): return repositories
        case .failure(let error): throw error
        }
    }
}

#Preview("Repositorios") {
    NavigationStack {
        GitHubReposView(profileURL: "https://github.com/octocat", service: PreviewGitHubService(result: .success([
            GitHubRepository(id: 1, name: "tienda-panaderia", description: "App de pedidos con SwiftUI y Firebase.", language: "Swift", stargazersCount: 4, fork: false, htmlUrl: URL(string: "https://github.com/octocat")!, updatedAt: Date().addingTimeInterval(-86_400 * 3)),
            GitHubRepository(id: 2, name: "Hello-World", description: nil, language: nil, stargazersCount: 0, fork: true, htmlUrl: URL(string: "https://github.com/octocat")!, updatedAt: nil)
        ])))
    }
}

#Preview("Límite de GitHub") {
    NavigationStack {
        GitHubReposView(profileURL: "https://github.com/octocat", service: PreviewGitHubService(result: .failure(.rateLimited(resetAt: Date().addingTimeInterval(1_800)))))
    }
}
#endif
