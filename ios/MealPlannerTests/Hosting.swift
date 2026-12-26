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

/// SwiftUI makes what VoiceOver would find only while something might ask for it, as a UI test does. Returns
/// how it was, to put it back when done.
///
/// These two calls are private, so an iOS to come may not have them. Then the tests that use this stop here,
/// at a `#require`. Do the same in a UI test instead, as one has this on by itself, and take this out.
@MainActor @discardableResult
func setAccessibility(on isOn: Bool) throws -> Bool {
    let library = try #require(dlopen("/usr/lib/libAccessibility.dylib", RTLD_LAZY))
    let get = try #require(dlsym(library, "_AXSAutomationEnabled"))
    let set = try #require(dlsym(library, "_AXSSetAutomationEnabled"))
    let wasOn = unsafeBitCast(get, to: (@convention(c) () -> Int32).self)() != 0
    unsafeBitCast(set, to: (@convention(c) (Int32) -> Void).self)(isOn ? 1 : 0)
    return wasOn
}

extension NSObject {
    /// What VoiceOver would find by this label, here or anywhere inside. To choose it, activate it.
    @MainActor
    func element(labelled label: String) -> NSObject? {
        if isAccessibilityElement, accessibilityLabel == label { return self }
        let inside = (accessibilityElements ?? []) + ((self as? UIView)?.subviews ?? [])
        return inside.lazy.compactMap { ($0 as? NSObject)?.element(labelled: label) }.first
    }
}
