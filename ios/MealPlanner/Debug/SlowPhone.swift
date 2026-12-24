#if DEBUG
import UIKit
import notify

/// What a slow phone does to a double tap, so that tests can see what becomes of it. Offline launches only.
@MainActor
enum SlowPhone {
    private static var token: Int32 = 0
    private static var hasSlowScreens = false

    /// Whenever a test posts the Darwin notification `uk.familymealplanner.offline.busy`, the main thread is
    /// held up for 0.7 s. Both touches of a double tap then wait, and are handled one straight after the other.
    ///
    /// With `-slowScreens` it is held up for 0.7 s as each new screen of setup comes up, see `screenChanged()`.
    static func listen(arguments: [String]) {
        hasSlowScreens = arguments.contains("-slowScreens")
        notify_register_dispatch("uk.familymealplanner.offline.busy", &token, .main) { _ in
            Thread.sleep(forTimeInterval: 0.7)
        }
    }

    /// What is on the main queue is still done, and drawn, all the way through. So anything that waits less than
    /// 0.7 s after the change is over by the time a touch from during the hold is handled. That can happen on a
    /// phone, but only now and then: waiting touches are usually handled first.
    static func screenChanged() {
        guard hasSlowScreens else { return }
        // Before the run loop next looks for touches. Not at once, as the main queue can't be emptied from
        // within itself.
        let hold = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeSources.rawValue, false, 0) { _, _ in
            MainActor.assumeIsolated {
                let end = CACurrentMediaTime() + 0.7
                while CACurrentMediaTime() < end {
                    emptyMainQueue(nil)
                    draw()
                    Thread.sleep(forTimeInterval: 0.02)
                }
            }
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), hold, .commonModes)
    }

    /// No frame comes round by itself during a hold.
    private static func draw() {
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            for window in scene.windows {
                window.rootViewController?.view.setNeedsLayout()
                window.rootViewController?.view.layoutIfNeeded()
            }
        }
        CATransaction.flush()
    }

    /// What the main run loop itself calls.
    private static let emptyMainQueue: @convention(c) (UnsafeMutableRawPointer?) -> Void = {
        guard let found = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "_dispatch_main_queue_callback_4CF") else {
            fatalError("The main queue is emptied some other way now")
        }
        return unsafeBitCast(found, to: (@convention(c) (UnsafeMutableRawPointer?) -> Void).self)
    }()
}
#endif
