//
//  ProfilePhotoEncoder.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 2/12/26.
//

import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Errores al preparar la foto de perfil, con mensajes en español.
nonisolated enum ProfilePhotoError: Error, Equatable, LocalizedError {
    /// No se pudo leer la foto desde la fototeca.
    case loadFailed
    /// El archivo no es una imagen que el sistema pueda abrir.
    case unreadableImage
    /// Ni con la calidad mínima la miniatura baja de 30 KB.
    case tooLarge

    var errorDescription: String? {
        switch self {
        case .loadFailed:
            return "No se pudo leer la foto elegida. Prueba con otra."
        case .unreadableImage:
            return "El archivo elegido no es una imagen válida."
        case .tooLarge:
            return "La foto pesa más de 30 KB incluso reducida. Prueba con otra."
        }
    }
}

/// Convierte la foto elegida en una miniatura JPEG en base64 para guardarla en el perfil.
/// Usa solo ImageIO (sin UIKit), así se puede ejecutar fuera del hilo principal.
nonisolated enum ProfilePhotoEncoder {

    /// Reduce la imagen a `ProfilePhoto.maximumPixelSize` por lado (respetando la orientación),
    /// la comprime en JPEG empezando en calidad 0,6 y la baja de a 0,1 hasta pesar como máximo 30 KB.
    static func makeThumbnailBase64(from data: Data) throws(ProfilePhotoError) -> String {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            throw .unreadableImage
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: ProfilePhoto.maximumPixelSize,
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw .unreadableImage
        }

        var quality = ProfilePhoto.initialQuality
        // El margen evita que el error de redondeo de 0,1 deje fuera la última calidad.
        while quality >= ProfilePhoto.minimumQuality - 0.001 {
            if let jpeg = jpegData(from: thumbnail, quality: quality), jpeg.count <= ProfilePhoto.maximumBytes {
                return jpeg.base64EncodedString()
            }
            quality -= 0.1
        }
        throw .tooLarge
    }

    private static func jpegData(from image: CGImage, quality: Double) -> Data? {
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            output as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil
        ) else {
            return nil
        }
        let properties = [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary
        CGImageDestinationAddImage(destination, image, properties)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return output as Data
    }
}
