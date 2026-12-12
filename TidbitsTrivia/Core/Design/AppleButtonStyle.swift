#if !os(tvOS)
import SwiftUI
import AuthenticationServices

/// Sign in with Apple in the app's appearance: black in light, white in dark
/// (Apple's guidance, and the approved Settings mockup). A fixed `.black` button
/// sits as a black hole on the dark sheet.
private struct AppearanceAppleButtonStyle: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    func body(content: Content) -> some View {
        content.signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
            // The style is baked in when the button is created; rebuild it on a flip.
            .id(colorScheme)
    }
}

extension View {
    func appearanceAppleButtonStyle() -> some View { modifier(AppearanceAppleButtonStyle()) }
}
#endif
