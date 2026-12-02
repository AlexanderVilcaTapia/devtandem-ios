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
    /// Al tomar un proyecto: otro junior lo tomó antes o ya no está disponible.
    case projectUnavailable
    /// Al evaluar un proyecto: otro mentor lo evaluó antes o ya no está abierto.
    case alreadyEvaluated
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

    /// Error al tomar un proyecto: las reglas rechazan la escritura si el proyecto ya no está evaluado,
    /// así que un permiso denegado se informa como "ya no está disponible".
    static func fromTaking(_ error: RemoteDataError) -> ProjectError {
        error == .permissionDenied ? .projectUnavailable : from(error)
    }

    /// Error al evaluar un proyecto: las reglas rechazan la escritura si el proyecto ya no está abierto
    /// (otro mentor se lo asignó), así que un permiso denegado se informa como "ya asignado".
    static func fromEvaluating(_ error: RemoteDataError) -> ProjectError {
        error == .permissionDenied ? .alreadyEvaluated : from(error)
    }

    var errorDescription: String? {
        switch self {
        case .network:
            return "No hay conexión a internet. Revisa tu conexión e inténtalo de nuevo."
        case .timeout:
            return "El servidor tardó demasiado en responder. Revisa tu conexión e inténtalo de nuevo."
        case .permissionDenied:
            return "No tienes permiso para esta acción. Contacta al administrador de DevTándem."
        case .projectUnavailable:
            return "Este proyecto ya no está disponible: otro junior lo tomó antes."
        case .alreadyEvaluated:
            return "Este proyecto ya fue asignado: otro mentor lo evaluó antes."
        case .sessionMissing:
            return "Tu sesión no está activa. Cierra sesión y vuelve a ingresar."
        case .unexpected(let code):
            return "Ocurrió un error inesperado (código \(code)). Inténtalo de nuevo."
        }
    }
}
