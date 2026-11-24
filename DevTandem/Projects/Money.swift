//
//  Money.swift
//  DevTandem
//
//  Created by Alexander Manuel Vilca Tapia on 24/11/26.
//

import Foundation

/// Formato de montos. Los montos de DevTándem son soles enteros y los pagos son simulados.
nonisolated enum Money {
    /// Monto en soles con formato peruano y sin decimales (por ejemplo, "S/ 1,500").
    static func soles(_ amount: Int) -> String {
        Decimal(amount).formatted(
            .currency(code: "PEN")
                .locale(Locale(identifier: "es_PE"))
                .precision(.fractionLength(0))
        )
    }
}
