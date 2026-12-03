//
//  PriceBreakdown.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 2/12/26.
//

import Foundation

/// Reparto del precio de un proyecto (pagos simulados), en soles enteros:
/// junior = 60 % redondeado hacia abajo, senior = 20 % redondeado hacia abajo
/// y la plataforma se queda con el resto, así las tres partes siempre suman el total.
nonisolated struct PriceBreakdown: Equatable, Sendable {
    static let juniorPercent = 60
    static let seniorPercent = 20

    let total: Int
    let junior: Int
    let senior: Int
    let platform: Int

    init(total: Int) {
        let total = max(0, total)
        self.total = total
        junior = total * Self.juniorPercent / 100
        senior = total * Self.seniorPercent / 100
        platform = total - junior - senior
    }

    /// Porcentaje que se muestra para la plataforma (el resto del 100 %).
    static var platformPercent: Int { 100 - juniorPercent - seniorPercent }
}
