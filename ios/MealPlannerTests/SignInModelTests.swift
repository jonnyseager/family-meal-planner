import AuthenticationServices
import Testing
@testable import MealPlanner

@MainActor
struct SignInModelTests {
    private let auth = FakeAuth()

    private func model(email: String = "a@b.co") -> SignInModel {
        let model = SignInModel(auth: auth)
        model.email = email
        return model
    }

    /// A model on the code screen.
    private func sentModel(code: String = "123456") async -> SignInModel {
        let model = model()
        await model.sendCode()
        model.code = code
        return model
    }

    // MARK: Sending the code

    @Test(arguments: ["not-an-email", "", "   ", "a@b", "@b.co", "a@.co", "a@b.", "a@@b.co", "a b@c.co", "a@b..co"])
    func anAddressThatCannotBeRightIsNotSent(email: String) async {
        let model = model(email: email)
        await model.sendCode()
        #expect(model.error == "Enter your email address, like name@example.com.")
        #expect(model.stage == .start)
        #expect(await auth.calls.isEmpty)
    }

    @Test func aGoodAddressIsSentOnce() async {
        let model = model()
        await model.sendCode()
        #expect(await auth.calls == [.send("a@b.co")])
        #expect(model.stage == .codeSent)
        #expect(model.error == nil)
        #expect(model.notice == nil)
        #expect(!model.isBusy)
    }

    @Test func spaceAroundTheAddressIsTrimmed() async {
        let model = model(email: "  sam.o+x@mail.example.co.uk \n")
        await model.sendCode()
        #expect(await auth.calls == [.send("sam.o+x@mail.example.co.uk")])
        #expect(model.email == "sam.o+x@mail.example.co.uk")
    }

    @Test func offlineIsSaidAndTheStageStays() async {
        await auth.fail(with: URLError(.notConnectedToInternet))
        let model = model()
        await model.sendCode()
        #expect(model.error == ServiceError.offline.message)
        #expect(model.stage == .start)
        #expect(!model.isBusy)
    }

    @Test func aNewCodeCanBeAskedFor() async {
        let model = await sentModel()
        model.code = "000"
        await model.verify()
        model.code = "000000"
        await model.sendCode()
        #expect(await auth.calls == [.send("a@b.co"), .send("a@b.co")])
        #expect(model.stage == .codeSent)
        #expect(model.error == nil)
        // The old code no longer works.
        #expect(model.code.isEmpty)
        #expect(model.notice == "We've sent a new code.")
    }

    @Test func aFailedResendStaysOnTheCodeScreen() async {
        let model = await sentModel()
        await auth.fail(with: ServiceError.tooManyRequests)
        await model.sendCode()
        #expect(model.stage == .codeSent)
        #expect(model.error == ServiceError.tooManyRequests.message)
        #expect(model.code == "123456")
        #expect(model.notice == nil)
    }

    // MARK: Checking the code

    @Test func aSpacedCodeIsChecked() async {
        let model = await sentModel(code: "123 456")
        await model.verify()
        #expect(await auth.calls.last == .verify("a@b.co", "123456"))
        #expect(model.error == nil)
        // Stays busy: the root view takes over.
        #expect(model.stage == .verifying)
        #expect(model.isBusy)
    }

    @Test func aShortCodeIsNotChecked() async {
        let model = await sentModel(code: "12345")
        await model.verify()
        #expect(model.error == ServiceError.emailCodeDoesNotWork.message)
        #expect(model.stage == .codeSent)
        #expect(await auth.calls == [.send("a@b.co")])
    }

    @Test func aWrongCodeIsKeptAndExplained() async {
        let model = await sentModel()
        await auth.fail(with: ServiceError.emailCodeDoesNotWork)
        await model.verify()
        #expect(model.error == ServiceError.emailCodeDoesNotWork.message)
        #expect(model.stage == .codeSent)
        #expect(model.code == "123456")
        #expect(!model.isBusy)
    }

    @Test func aCancelledCheckSaysNothing() async {
        let model = await sentModel()
        await auth.fail(with: CancellationError())
        await model.verify()
        #expect(model.error == nil)
        #expect(model.stage == .codeSent)
        #expect(model.code == "123456")
        #expect(!model.isBusy)
    }

    @Test func aCancelledSendSaysNothing() async {
        await auth.fail(with: CancellationError())
        let model = model()
        await model.sendCode()
        #expect(model.error == nil)
        #expect(model.stage == .start)
        #expect(!model.isBusy)
    }

    @Test func aDifferentEmailStartsAgain() async {
        let model = await sentModel(code: "12")
        await model.verify()
        model.useDifferentEmail()
        #expect(model.stage == .start)
        #expect(model.code.isEmpty)
        #expect(model.error == nil)
        #expect(model.email == "a@b.co")
    }

    // MARK: One thing at a time

    @Test func aSecondSendWaitsForTheFirst() async {
        await auth.hold()
        let model = model()
        let first = Task { await model.sendCode() }
        await auth.waitForCall()
        #expect(model.isBusy)
        await model.sendCode()
        await auth.release()
        await first.value
        #expect(await auth.calls == [.send("a@b.co")])
    }

    @Test func aSecondCheckWaitsForTheFirst() async {
        let model = await sentModel()
        await auth.hold()
        let first = Task { await model.verify() }
        await auth.waitForCall(count: 2)
        #expect(model.stage == .verifying)
        await model.verify()
        await model.sendCode()
        model.useDifferentEmail()
        #expect(model.stage == .verifying)
        await auth.release()
        await first.value
        #expect(await auth.calls == [.send("a@b.co"), .verify("a@b.co", "123456")])
    }

    // MARK: Apple

    private func appleRequest() -> ASAuthorizationAppleIDRequest {
        ASAuthorizationAppleIDProvider().createRequest()
    }

    @Test func appleGetsTheHashAndSupabaseTheRawNonce() async throws {
        let model = model()
        let request = appleRequest()
        model.prepareApple(request)
        #expect(request.requestedScopes == [.email])
        await model.finishApple(identityToken: Data("token".utf8))

        let call = try #require(await auth.calls.first)
        guard case let .apple(token, rawNonce) = call else {
            Issue.record("expected an Apple sign-in, got \(call)")
            return
        }
        #expect(token == "token")
        #expect(request.nonce == AppleNonce.sha256(rawNonce))
        #expect(model.error == nil)
    }

    @Test func eachAppleRequestHasItsOwnNonce() {
        let model = model()
        let first = appleRequest()
        let second = appleRequest()
        model.prepareApple(first)
        model.prepareApple(second)
        #expect(first.nonce != nil)
        #expect(first.nonce != second.nonce)
    }

    @Test func aMissingAppleTokenIsUnexpected() async {
        let model = model()
        model.prepareApple(appleRequest())
        await model.finishApple(identityToken: nil)
        #expect(model.error == "Something went wrong. Try again.")
        #expect(!model.isBusy)
        #expect(await auth.calls.isEmpty)
    }

    @Test func cancellingAppleSaysNothing() async {
        let model = model()
        model.prepareApple(appleRequest())
        #expect(model.isBusy)
        await model.finishApple(.failure(ASAuthorizationError(.canceled)))
        #expect(model.error == nil)
        #expect(!model.isBusy)
    }

    @Test func anotherAppleFailureIsExplained() async {
        let model = model()
        model.prepareApple(appleRequest())
        await model.finishApple(.failure(ASAuthorizationError(.failed)))
        #expect(model.error == "Something went wrong. Try again.")
        #expect(!model.isBusy)
    }

    @Test func aRefusedAppleSignInIsExplained() async {
        await auth.fail(with: URLError(.notConnectedToInternet))
        let model = model()
        model.prepareApple(appleRequest())
        await model.finishApple(identityToken: Data("token".utf8))
        #expect(model.error == ServiceError.offline.message)
        #expect(!model.isBusy)
    }

    @Test func noEmailCodeWhileAppleIsInFlight() async {
        let model = model()
        model.prepareApple(appleRequest())
        await model.sendCode()
        #expect(await auth.calls.isEmpty)

        await auth.hold()
        let apple = Task { await model.finishApple(identityToken: Data("token".utf8)) }
        await auth.waitForCall()
        await model.sendCode()
        await model.finishApple(identityToken: Data("token".utf8))
        await auth.release()
        await apple.value
        #expect(await auth.calls.count == 1)
    }
}

private actor FakeAuth: AuthServicing {
    enum Call: Equatable {
        case apple(token: String, rawNonce: String)
        case send(String)
        case verify(String, String)
    }

    private(set) var calls: [Call] = []
    private var failure: (any Error)?
    private var holding = false
    private var held: [CheckedContinuation<Void, Never>] = []

    nonisolated var sessionChanges: AsyncStream<Bool> { AsyncStream { $0.finish() } }

    func fail(with error: any Error) { failure = error }
    /// Calls made from now on wait for `release`.
    func hold() { holding = true }
    func release() {
        holding = false
        held.forEach { $0.resume() }
        held = []
    }
    func waitForCall(count: Int = 1) async {
        // Bounded, so a model that never calls fails the test rather than hanging it.
        for _ in 0..<1000 where calls.count < count { try? await Task.sleep(for: .milliseconds(1)) }
    }

    func signInWithApple(idToken: String, rawNonce: String) async throws {
        try await record(.apple(token: idToken, rawNonce: rawNonce))
    }
    func sendEmailCode(to email: String) async throws { try await record(.send(email)) }
    func verifyEmailCode(email: String, code: String) async throws { try await record(.verify(email, code)) }
    func signOut() async throws {}

    private func record(_ call: Call) async throws {
        calls.append(call)
        if holding { await withCheckedContinuation { held.append($0) } }
        if let failure { throw failure }
    }
}
