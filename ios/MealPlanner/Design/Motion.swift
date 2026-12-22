import SwiftUI

enum Motion {
    /// A snappy spring, or a short fade-like ease when Reduce Motion is on.
    static func spring(_ reduce: Bool) -> Animation {
        reduce ? .easeInOut(duration: 0.2) : .snappy
    }
}
