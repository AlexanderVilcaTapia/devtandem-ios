//
//  LiveProjectStatusSection.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 3/12/26.
//

import SwiftUI

/// Aviso arriba de un detalle o formulario cuando el estado del proyecto no está confirmado en vivo:
/// el listener falló (con "Reintentar") o ya no se puede seguir el proyecto (con el motivo).
/// No muestra nada mientras carga o si está en vivo.
struct LiveProjectStatusSection: View {
    let liveProject: LiveProjectViewModel

    var body: some View {
        switch liveProject.state {
        case .loading, .live:
            EmptyView()
        case .closed(let reason):
            Section {
                Label(reason, systemImage: "lock.fill")
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Volver a comprobar") {
                    liveProject.retry()
                }
            } footer: {
                Text("Lo que ves es el último estado conocido del proyecto.")
            }
        case .failed(let error):
            Section {
                Label(error.errorDescription ?? "No se pudo cargar el proyecto.", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Reintentar") {
                    liveProject.retry()
                }
            } footer: {
                Text(liveProject.blockedReason ?? "")
            }
        }
    }
}

extension View {
    /// Escucha el proyecto mientras esta vista está en pantalla; el listener se quita al salir.
    /// Las pantallas que se apilan sobre el detalle (comparador, detalle del postulante) también lo llaman:
    /// al apilarlas, el detalle desaparece y SwiftUI cancela su `.task`, así que el listener pasa a la de arriba.
    func followingLiveProject(_ liveProject: LiveProjectViewModel?) -> some View {
        task(id: liveProject?.reloadToken) {
            await liveProject?.load()
        }
    }
}
