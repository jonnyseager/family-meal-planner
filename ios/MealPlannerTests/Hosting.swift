import SwiftUI
import Testing

/// Puts a view in a window of the test host, so that it is laid out and drawn as in the app.
/// The window is the screen's size unless told otherwise. Hide it when done.
@MainActor
func host(_ view: some View, size: CGSize? = nil) throws -> UIWindow {
    let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
    let window = UIWindow(windowScene: scene)
    if let size { window.frame = CGRect(origin: .zero, size: size) }
    window.rootViewController = UIHostingController(rootView: view)
    window.isHidden = false
    return window
}

extension UIView {
    /// The first view of a kind, this one or any inside it.
    func first<Found: UIView>(_ kind: Found.Type) -> Found? {
        self as? Found ?? subviews.lazy.compactMap { $0.first(kind) }.first
    }
}
