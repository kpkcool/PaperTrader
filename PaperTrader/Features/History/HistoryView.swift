//
//  HistoryView.swift
//  PaperTrader
//

import SwiftUI

/// Placeholder: filled in when the History screen is built.
struct HistoryView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView("History", systemImage: "list.bullet.rectangle", description: Text("Your past trades"))
                .navigationTitle("History")
        }
    }
}

#Preview {
    HistoryView()
}
