//
//  ProjectError.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 24/11/26.
//

import Foundation

/// Error de una operación con proyectos, con su mensaje en español para la UI.
nonisolated enum ProjectError: LocalizedError, Equatable {
    case network
    case timeout
    case permissionDenied
    /// Al postular o retirarse: el senior ya eligió a un junior (o el perfil cambió y el snapshot ya no coincide).
    case notAvailableForApplications
    /// Al elegir junior: ya hay uno elegido o el junior retiró su postulación.
    case juniorAlreadyChosen
    /// Antes de postular: el perfil guarda tecnologías con el formato anterior (texto libre, no ids del banco).
    case profileNeedsUpdate
    /// Al enviar o retirar una propuesta: el cliente ya aceptó otra y el proyecto dejó de estar abierto.
    case notOpenAnymore
    /// Al editar o retirar una propuesta que el cliente ya aceptó: es vinculante.
    case proposalBinding
    /// Al aceptar: la propuesta cambió, se retiró o el proyecto ya tiene senior.
    case proposalChanged
    /// No hay uid de sesión (la sesión se cerró o no terminó de cargar).
    case sessionMissing
    case unexpected(code: Int)

    /// Error al leer o crear proyectos.
    static func from(_ error: RemoteDataError) -> ProjectError {
        switch error {
        case .network: return .network
        case .timeout: return .timeout
        case .permissionDenied: return .permissionDenied
        case .notFound: return .unexpected(code: -404)
        case .incomplete: return .unexpected(code: -422)
        case .unexpected(let code): return .unexpected(code: code)
        }
    }

    /// Error al postular o retirarse: las reglas rechazan la escritura si el proyecto ya no espera junior.
    static func fromApplying(_ error: RemoteDataError) -> ProjectError {
        error == .permissionDenied ? .notAvailableForApplications : from(error)
    }

    /// Error al elegir junior: las reglas lo rechazan si el proyecto ya no espera junior o si la
    /// postulación ya no existe.
    static func fromSelecting(_ error: RemoteDataError) -> ProjectError {
        error == .permissionDenied ? .juniorAlreadyChosen : from(error)
    }

    /// Error al enviar, editar o retirar una propuesta. Las reglas rechazan la escritura si el proyecto
    /// ya no está abierto: si la propuesta es la aceptada, es vinculante; si no, el cliente eligió otra.
    static func fromProposalWrite(_ error: RemoteDataError, isAccepted: Bool) -> ProjectError {
        guard error == .permissionDenied else { return from(error) }
        return isAccepted ? .proposalBinding : .notOpenAnymore
    }

    /// Error al aceptar una propuesta: las reglas la rechazan si ya no coincide con la guardada
    /// (el senior la editó o la retiró) o si el proyecto ya no está abierto.
    static func fromAccepting(_ error: RemoteDataError) -> ProjectError {
        error == .permissionDenied ? .proposalChanged : from(error)
    }

    var errorDescription: String? {
        switch self {
        case .network:
            return "No hay conexión a internet. Revisa tu conexión e inténtalo de nuevo."
        case .timeout:
            return "El servidor tardó demasiado en responder. Revisa tu conexión e inténtalo de nuevo."
        case .permissionDenied:
            return "No tienes permiso para esta acción. Contacta al administrador de DevTándem."
        case .notAvailableForApplications:
            return "No se pudo completar: el senior ya eligió a un junior o tu perfil cambió. Vuelve a abrir el proyecto e inténtalo de nuevo."
        case .juniorAlreadyChosen:
            return "No se pudo elegir: este proyecto ya tiene un junior elegido o el junior retiró su postulación."
        case .profileNeedsUpdate:
            return "Tu perfil guarda tecnologías con un formato anterior. Ve a Perfil → Editar perfil, elige tus tecnologías del banco y guarda; luego vuelve a postular."
        case .notOpenAnymore:
            return "Este proyecto ya no recibe propuestas: el cliente ya eligió a un senior."
        case .proposalBinding:
            return "Tu propuesta ya fue aceptada y es vinculante: no se puede editar ni retirar."
        case .proposalChanged:
            return "No se pudo aceptar: el senior cambió o retiró su propuesta, o el proyecto ya tiene senior. Revisa la lista actualizada e inténtalo de nuevo."
        case .sessionMissing:
            return "Tu sesión no está activa. Cierra sesión y vuelve a ingresar."
        case .unexpected(let code):
            return "Ocurrió un error inesperado (código \(code)). Inténtalo de nuevo."
        }
    }
}
