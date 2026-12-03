//
//  AvatarView.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 2/12/26.
//

import SwiftUI
import UIKit

/// Avatar circular: la foto de perfil si hay, o las iniciales sobre el color del rol.
/// La foto (base64) se decodifica en segundo plano para no trabar el hilo principal.
struct AvatarView: View {
    let name: String
    let tint: Color
    let size: CGFloat
    var photoBase64: String?
    var font: Font = .title2.weight(.bold)

    @State private var image: UIImage?

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Text(ProfileHeader.initials(from: name))
                    .font(font)
                    .foregroundStyle(Color.onAccent)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(tint.gradient)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityHidden(true)
        .task(id: photoBase64) {
            image = await Self.decode(photoBase64)
        }
    }

    /// Decodifica fuera del hilo principal. Una foto inválida se ignora y quedan las iniciales.
    private static func decode(_ base64: String?) async -> UIImage? {
        guard let base64 else { return nil }
        let decoded = await Task.detached(priority: .utility) { () -> DecodedPhoto? in
            guard let data = Data(base64Encoded: base64),
                  let image = UIImage(data: data)
            else {
                return nil
            }
            // Fuerza la decodificación aquí y no al dibujar en el hilo principal.
            return DecodedPhoto(image: image.preparingForDisplay() ?? image)
        }.value
        return decoded?.image
    }
}

/// Imagen ya decodificada que cruza de la tarea en segundo plano al hilo principal.
/// Un `UIImage` no se modifica después de crearse, por eso es seguro compartirlo.
private nonisolated struct DecodedPhoto: @unchecked Sendable {
    let image: UIImage
}

/// Quién está usando la app: su uid y su foto. Lo inyecta `HomeView` para que el encabezado
/// y el detalle de proyectos muestren la foto propia (las reglas no dejan leer perfiles ajenos).
nonisolated struct ViewerIdentity: Equatable, Sendable {
    var uid: String?
    var photoBase64: String?
}

private nonisolated struct ViewerIdentityKey: EnvironmentKey {
    static let defaultValue = ViewerIdentity()
}

extension EnvironmentValues {
    nonisolated var viewerIdentity: ViewerIdentity {
        get { self[ViewerIdentityKey.self] }
        set { self[ViewerIdentityKey.self] = newValue }
    }
}

#if DEBUG
#Preview("Avatares") {
    HStack(spacing: 16) {
        AvatarView(name: "Rosa Quispe", tint: UserRole.client.tint, size: 60)
        AvatarView(name: "Diego Mamani", tint: UserRole.junior.tint, size: 44, font: .headline)
        AvatarView(name: "Lucía Paredes", tint: UserRole.mentor.tint, size: 28, font: .caption.weight(.bold))
    }
    .padding()
}
#endif
