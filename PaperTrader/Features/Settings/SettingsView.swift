//
//  SettingsView.swift
//  PaperTrader
//

import SwiftUI

/// Placeholder: filled in when the Settings screen is built.
struct SettingsView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView("Settings", systemImage: "gearshape", description: Text("Reset account and data source"))
                .navigationTitle("Settings")
        }
    }
}

#Preview {
    SettingsView()
}
