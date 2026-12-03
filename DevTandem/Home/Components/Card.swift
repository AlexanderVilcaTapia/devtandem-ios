//
//  Card.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 24/11/26.
//

import SwiftUI

/// Tarjeta con esquinas redondeadas y un título opcional.
struct Card<Content: View>: View {
    private let title: String?
    private let systemImage: String?
    private let content: Content

    init(
        _ title: String? = nil,
        systemImage: String? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.systemImage = systemImage
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title {
                header(title)
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color.cardBackground, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .contain)
    }

    private func header(_ title: String) -> some View {
        Group {
            if let systemImage {
                Label(title, systemImage: systemImage)
            } else {
                Text(title)
            }
        }
        .font(.headline)
        .accessibilityAddTraits(.isHeader)
    }
}

#Preview("Tarjetas") {
    ScrollView {
        VStack(spacing: 16) {
            Card("Tu empresa", systemImage: "building.2") {
                Text("Bodega Los Andes")
            }
            Card {
                Text("Tarjeta sin título")
            }
        }
        .padding()
    }
    .background(Color.screenBackground)
}

#Preview("Tarjetas · oscuro · XXXL") {
    ScrollView {
        VStack(spacing: 16) {
            Card("Proyectos", systemImage: "folder") {
                Text("Contenido de ejemplo")
            }
        }
        .padding()
    }
    .background(Color.screenBackground)
    .preferredColorScheme(.dark)
    .environment(\.dynamicTypeSize, .accessibility3)
}
