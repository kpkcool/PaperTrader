//
//  Card.swift
//  PaperTrader
//

import SwiftUI

extension View {
    /// A rounded panel on the grouped background. System colors adapt to dark mode automatically.
    func card() -> some View {
        padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
