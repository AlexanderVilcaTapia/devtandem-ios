//
//  PriceBreakdownCard.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 2/12/26.
//

import SwiftUI

/// Reparto 60/20/20 de un precio: total, junior, senior y plataforma, con una barra proporcional.
/// Resalta la parte del rol que mira: el cliente ve resaltado el total que paga; el junior y el senior,
/// lo que reciben. Funciona dentro de un `Form` o una `List`.
struct PriceBreakdownCard: View {
    let breakdown: PriceBreakdown
    /// Rol de quien mira (nil para no resaltar nada).
    let viewerRole: UserRole?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            row(
                title: "Precio total",
                detail: viewerRole == .client ? "Lo que pagas, en custodia por hito" : "Lo que paga el cliente",
                amount: breakdown.total,
                tint: UserRole.client.tint,
                isHighlighted: viewerRole == .client
            )
            .font(.headline)

            ShareBar(breakdown: breakdown)
                .frame(height: 8)
                .accessibilityHidden(true)

            row(
                title: "Junior · \(PriceBreakdown.juniorPercent) %",
                detail: viewerRole == .junior ? "Lo que recibes" : nil,
                amount: breakdown.junior,
                tint: UserRole.junior.tint,
                isHighlighted: viewerRole == .junior
            )
            row(
                title: "Senior · \(PriceBreakdown.seniorPercent) %",
                detail: viewerRole == .mentor ? "Lo que recibes" : nil,
                amount: breakdown.senior,
                tint: UserRole.mentor.tint,
                isHighlighted: viewerRole == .mentor
            )
            row(
                title: "Plataforma · \(PriceBreakdown.platformPercent) %",
                detail: nil,
                amount: breakdown.platform,
                tint: .secondary,
                isHighlighted: false
            )
        }
        .padding(.vertical, 4)
        .animation(.default, value: breakdown)
        .accessibilityElement(children: .combine)
    }

    private func row(title: String, detail: String?, amount: Int, tint: Color, isHighlighted: Bool) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Circle()
                .fill(tint)
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .fontWeight(isHighlighted ? .semibold : .regular)
                if let detail {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            Text(Money.soles(amount))
                .monospacedDigit()
                .fontWeight(isHighlighted ? .bold : .regular)
                .contentTransition(.numericText())
        }
        .padding(.horizontal, isHighlighted ? 8 : 0)
        .padding(.vertical, isHighlighted ? 6 : 0)
        .background {
            if isHighlighted {
                RoundedRectangle(cornerRadius: 8)
                    .fill(tint.opacity(0.14))
            }
        }
    }
}

/// Barra con las tres partes del reparto, proporcional a cada monto.
private struct ShareBar: View {
    let breakdown: PriceBreakdown

    var body: some View {
        GeometryReader { proxy in
            let total = max(breakdown.total, 1)
            let width = proxy.size.width
            HStack(spacing: 2) {
                segment(UserRole.junior.tint, width: width * CGFloat(breakdown.junior) / CGFloat(total))
                segment(UserRole.mentor.tint, width: width * CGFloat(breakdown.senior) / CGFloat(total))
                segment(Color.secondary.opacity(0.5), width: width * CGFloat(breakdown.platform) / CGFloat(total))
            }
            .frame(width: width, alignment: .leading)
            .opacity(breakdown.total == 0 ? 0.3 : 1)
        }
    }

    private func segment(_ color: Color, width: CGFloat) -> some View {
        Capsule()
            .fill(color)
            .frame(width: max(width - 2, 0))
    }
}

#if DEBUG
#Preview("Reparto") {
    List {
        Section("Senior") {
            PriceBreakdownCard(breakdown: PriceBreakdown(total: 1_999), viewerRole: .mentor)
        }
        Section("Cliente") {
            PriceBreakdownCard(breakdown: PriceBreakdown(total: 1_500), viewerRole: .client)
        }
    }
}
#endif
