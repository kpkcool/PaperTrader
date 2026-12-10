//
//  Toast.swift
//  PaperTrader
//

import Foundation
import SwiftUI

/// A short message shown at the bottom of the screen that dismisses itself.
struct Toast: Equatable, Identifiable {
    enum Style {
        case success
        case failure
    }

    let id = UUID()
    let message: String
    let style: Style
}

private struct ToastModifier: View {
    let toast: Toast?
    let onDismiss: () -> Void

    var body: some View {
        if let toast {
            Label(toast.message, systemImage: toast.style == .success ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(foreground(for: toast.style))
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(background(for: toast.style), in: Capsule())
                .shadow(color: .black.opacity(0.15), radius: 10, y: 4)
                .padding(.horizontal)
                .padding(.bottom, 12)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .onTapGesture(perform: onDismiss)
                // Shown for 2.5 seconds; a new toast restarts the timer because its id changes.
                .task(id: toast.id) {
                    try? await Task.sleep(for: .seconds(2.5))
                    onDismiss()
                }
                .accessibilityAddTraits(.isStaticText)
                .onAppear {
                    // VoiceOver users would otherwise never hear a message that disappears on its own.
                    AccessibilityNotification.Announcement(toast.message).post()
                }
        }
    }

    // Success uses the inverted label color (dark pill in light mode, light pill in dark mode),
    // like the system's own toasts, so it always stands out from the background.
    private func foreground(for style: Toast.Style) -> Color {
        style == .success ? Color(.systemBackground) : .white
    }

    private func background(for style: Toast.Style) -> Color {
        style == .success ? Color(.label).opacity(0.9) : Color.red.opacity(0.9)
    }
}

extension View {
    /// Shows `toast` over the bottom of this view. `onDismiss` should set it back to nil.
    func toast(_ toast: Toast?, onDismiss: @escaping () -> Void) -> some View {
        overlay(alignment: .bottom) {
            ToastModifier(toast: toast, onDismiss: onDismiss)
        }
        .animation(.snappy, value: toast)
        .sensoryFeedback(trigger: toast) { _, new in
            switch new?.style {
            case .success: .success
            case .failure: .error
            case nil: nil
            }
        }
    }
}
