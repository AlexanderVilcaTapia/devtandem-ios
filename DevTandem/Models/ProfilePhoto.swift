//
//  ProfilePhoto.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 2/12/26.
//

import Foundation

/// Límites de la foto de perfil. La foto no usa Firebase Storage (exige el plan Blaze, de pago):
/// se guarda como miniatura JPEG en base64 dentro del perfil, en `/users/{uid}/photoBase64`.
/// Las reglas de Realtime Database usan los mismos valores (las comprueba `DatabaseRulesTests`).
nonisolated enum ProfilePhoto {
    /// Lado mayor de la miniatura, en píxeles.
    static let maximumPixelSize = 256
    /// Calidad JPEG con la que se empieza; se baja si la imagen pasa del máximo.
    static let initialQuality = 0.6
    /// Calidad mínima que se intenta antes de rendirse.
    static let minimumQuality = 0.1
    /// Tamaño máximo del JPEG: 30 KB.
    static let maximumBytes = 30 * 1024
    /// Largo máximo del texto en base64: 4 caracteres por cada 3 bytes (30 KB → 40 960).
    static let maximumBase64Length = (maximumBytes + 2) / 3 * 4
    /// Todo JPEG empieza con los bytes FF D8 FF, que en base64 se escriben "/9j/".
    static let jpegBase64Prefix = "/9j/"
}
