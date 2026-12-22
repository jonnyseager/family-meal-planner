import Foundation
import Testing

struct TestHostTests {
    /// The app that hosts unit tests must not start the real sign-in service, which can use the network.
    @Test func theHostAppUsesTheOfflineSignIn() {
        #expect(ProcessInfo.processInfo.arguments.contains("-signedOut"))
    }
}
