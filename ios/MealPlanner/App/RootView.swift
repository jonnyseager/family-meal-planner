import SwiftUI

/// Signed out shows sign-in. Signed in is a placeholder until the app has its phases.
struct RootView: View {
    let auth: AuthServicing
    /// Nil until the stored session has been read.
    @State private var isSignedIn: Bool?

    var body: some View {
        Group {
            switch isSignedIn {
            case nil:
                Color.clear
            case false?:
                SignInView(auth: auth)
            case true?:
                Text("Signed in")
                    .font(.bodyText)
                    .foregroundStyle(Palette.ink)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Palette.background)
        .task {
            for await signedIn in auth.sessionChanges {
                isSignedIn = signedIn
            }
        }
    }
}
