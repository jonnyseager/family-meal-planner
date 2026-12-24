import SwiftUI

/// Ignores a touch meant for the screen before this one. Something else is under the finger by then, and
/// the second touch of a double tap would choose it unseen: an allergy, or the switch that says everyone's
/// have been checked.
///
/// What matters is when the finger came down, not when the app gets round to it. A slow phone can hold
/// the second touch of a double tap back until long after a new screen is up, or handle it before one is.
struct DoubleTapGuard: ViewModifier {
    /// Longer than there is between the touches of a double tap.
    nonisolated static let pause: TimeInterval = 0.4

    /// Where the person has got to. Asked again at every touch, as it can change before the view does.
    let place: () -> [AnyHashable]

    func body(content: Content) -> some View {
        content.overlay {
            Shield(place: place(), latest: place).ignoresSafeArea()
        }
    }

    /// Whether a touch counts. All times are in seconds since the device started.
    /// - Parameter shown: When what is on screen was first shown, or nil if something else is on its way.
    nonisolated static func counts(fingerDown: TimeInterval, shown: TimeInterval?) -> Bool {
        guard let shown else { return false }
        return fingerDown > shown + pause
    }

    private struct Shield: UIViewRepresentable {
        let place: [AnyHashable]
        let latest: () -> [AnyHashable]

        func makeUIView(context: Context) -> TouchShield { TouchShield(place: place) }

        func updateUIView(_ shield: TouchShield, context: Context) {
            shield.latest = latest
            shield.change(to: place)
        }
    }
}

/// Clear, and over everything. It takes the touches that don't count, and lets the rest through.
final class TouchShield: UIView {
    var latest: () -> [AnyHashable]
    private var place: [AnyHashable]
    /// Nil from a change until it has been shown. What is there from the start can be touched at once.
    private var shown: TimeInterval? = -.infinity
    private var nextFrame: CADisplayLink?

    init(place: [AnyHashable]) {
        self.place = place
        latest = { place }
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not from a storyboard") }

    func change(to new: [AnyHashable]) {
        guard new != place else { return }
        place = new
        shown = nil
        nextFrame?.invalidate()
        nextFrame = CADisplayLink(target: self, selector: #selector(show))
        nextFrame?.add(to: .main, forMode: .common)
    }

    /// The change has been sent to the screen by the first frame after it.
    @objc private func show(_ frame: CADisplayLink) {
        // Later than it was due, if the main thread has been held up.
        shown = max(frame.targetTimestamp, CACurrentMediaTime())
        frame.invalidate()
        nextFrame = nil
    }

    /// Only a touch can choose something, and a click is one. A pointer moving over the screen can't, nor
    /// can a trackpad's scroll. With no event it is only a question of what is where.
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard let event, event.type == .touches else { return nil }
        let isShown = latest() == place
        let counts = DoubleTapGuard.counts(fingerDown: event.timestamp, shown: isShown ? shown : nil)
        return counts ? nil : self
    }
}
