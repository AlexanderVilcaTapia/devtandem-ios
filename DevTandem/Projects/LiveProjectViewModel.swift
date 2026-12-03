//
//  LiveProjectViewModel.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 3/12/26.
//

import Foundation
import Observation

/// Un proyecto escuchado en vivo (`/projects/{id}`) para las pantallas de detalle y edición.
/// Cada detalle crea uno y lo comparte con sus hijos (hoja de propuesta, comparador, postulantes),
/// así hay un solo listener por pantalla. La vista llama a `load()` desde `.task(id: reloadToken)`:
/// al salir, la tarea se cancela y el repositorio quita el listener.
///
/// Las acciones que dependen del estado (enviar, aceptar, postular, elegir) exigen `isLive`:
/// mientras carga, si falló o si se perdió el acceso, quedan deshabilitadas.
@MainActor
@Observable
final class LiveProjectViewModel {

    enum State: Equatable {
        case loading
        /// El proyecto llegó del servidor y el listener sigue activo.
        case live
        /// Ya no se puede seguir el proyecto. Lleva el motivo para la UI.
        case closed(String)
        case failed(ProjectError)
    }

    static let closedForMentor = "El cliente ya aceptó una propuesta; esta ya no se puede modificar."
    static let closedForJunior = "El senior ya eligió a un junior."
    static let missingMessage = "Este proyecto ya no existe."

    /// Último estado conocido del proyecto (empieza con el que llegó de la lista).
    private(set) var project: Project
    private(set) var state: State = .loading
    /// Cambia al pedir "Reintentar": la vista vuelve a iniciar `load()`.
    private(set) var reloadToken = 0

    let viewerRole: UserRole
    let uid: String?
    @ObservationIgnored private let repository: ProjectRepository

    init(project: Project, repository: ProjectRepository, viewerRole: UserRole, uid: String?) {
        self.project = project
        self.repository = repository
        self.viewerRole = viewerRole
        self.uid = uid
    }

    /// true si el estado del proyecto está confirmado en vivo: solo así se habilitan las acciones.
    var isLive: Bool { state == .live }

    /// Motivo para mostrar si el estado no está confirmado (nil mientras carga o si está en vivo).
    var blockedReason: String? {
        switch state {
        case .loading, .live:
            return nil
        case .closed(let reason):
            return reason
        case .failed:
            return "No se pudo confirmar el estado del proyecto. Las acciones quedan bloqueadas hasta que se vuelva a cargar."
        }
    }

    /// Escucha el proyecto hasta que la tarea se cancele o Firebase cancele el listener.
    func load() async {
        state = .loading
        for await event in repository.project(id: project.id) {
            switch event {
            case .loaded(.found(let updated)):
                project = updated
                state = .live
            case .loaded(.missing):
                state = .closed(Self.missingMessage)
            case .loaded(.invalid):
                state = .failed(ProjectError.from(.incomplete))
            case .failed(let error):
                state = lostAccessReason(for: error).map(State.closed) ?? .failed(ProjectError.from(error))
            }
        }
    }

    func retry() {
        reloadToken += 1
    }

    /// Las reglas solo dejan leer el proyecto al senior mientras está abierto (o si es el suyo) y al junior
    /// mientras espera junior (o si lo eligieron). Si la lectura se niega justo en esos casos, es que el
    /// estado cambió: el cliente aceptó otra propuesta o el senior eligió a otro junior.
    private func lostAccessReason(for error: RemoteDataError) -> String? {
        guard error == .permissionDenied else { return nil }
        switch viewerRole {
        case .mentor where project.status == .open && project.mentorId != uid:
            return Self.closedForMentor
        case .junior where project.status == .evaluated && project.juniorId != uid:
            return Self.closedForJunior
        default:
            return nil
        }
    }
}
