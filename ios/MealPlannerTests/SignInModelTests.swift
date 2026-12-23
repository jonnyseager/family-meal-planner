import AuthenticationServices
import SwiftUI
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

    // MARK: The refused code

    @Test func editingARefusedCodeClearsTheMessage() async {
        let model = await sentModel()
        #expect(!model.isCodeWrong)
        await auth.fail(with: ServiceError.emailCodeDoesNotWork)
        await model.verify()
        #expect(model.isCodeWrong)
        // The field may write the same text again.
        model.code = "123456"
        #expect(model.isCodeWrong)
        model.code = "12345"
        #expect(!model.isCodeWrong)
        #expect(model.error == nil)
    }

    @Test func anotherMessageStaysAsTheCodeIsEdited() async {
        let model = await sentModel()
        await auth.fail(with: URLError(.notConnectedToInternet))
        await model.verify()
        #expect(!model.isCodeWrong)
        model.code = "12345"
        #expect(model.error == ServiceError.offline.message)
    }

    // MARK: The address the code went to

    @Test func theCodeBelongsToTheAddressItWasSentTo() async {
        await auth.hold()
        let model = model(email: "typo@b.co")
        let send = Task { await model.sendCode() }
        await auth.waitForCall()
        model.email = "fixed@b.co"
        await auth.release()
        await send.value

        #expect(model.sentEmail == "typo@b.co")
        #expect(model.codeSentSentence == "We've sent a 6-digit code to typo@b.co.")
        model.code = "123456"
        await auth.fail(with: ServiceError.emailCodeDoesNotWork)
        await model.verify()
        #expect(await auth.calls.last == .verify("typo@b.co", "123456"))
        await model.sendCode()
        #expect(await auth.calls.last == .send("typo@b.co"))
    }

    @Test func aDifferentAddressGetsItsOwnCode() async {
        let model = await sentModel()
        model.useDifferentEmail()
        model.email = "other@b.co"
        await model.sendCode()
        #expect(model.sentEmail == "other@b.co")
        #expect(await auth.calls.last == .send("other@b.co"))
    }

    // MARK: Checking as soon as the code is complete

    private var checks: [FakeAuth.Call] {
        get async {
            await auth.calls.filter { if case .verify = $0 { true } else { false } }
        }
    }

    /// Types each value in turn, as the screen reports them.
    private func type(_ values: String..., into model: SignInModel) async {
        for value in values {
            model.code = value
            await model.codeChanged()
        }
    }

    private func refusingModel() async -> SignInModel {
        let model = await sentModel(code: "")
        await auth.fail(with: ServiceError.emailCodeDoesNotWork)
        return model
    }

    @Test func theSixthDigitChecksTheCode() async {
        let model = await refusingModel()
        await type("1", "12345", into: model)
        #expect(await checks.isEmpty)
        #expect(model.error == nil)
        await type("123456", into: model)
        #expect(await checks == [.verify("a@b.co", "123456")])
        #expect(model.error == ServiceError.emailCodeDoesNotWork.message)
    }

    @Test func aPastedCodeIsChecked() async {
        let model = await refusingModel()
        await type("123 456", into: model)
        #expect(await checks == [.verify("a@b.co", "123456")])
    }

    @Test func theSameDigitsAreNotTriedAgainByThemselves() async {
        let model = await refusingModel()
        // A space, then the field being restored, then the last digit typed again.
        await type("123456", "123 456", "123456", "12345", "123456", into: model)
        #expect(await checks.count == 1)
        // The answer to them still stands.
        #expect(model.isCodeWrong)
    }

    @Test func aRefusedCodeTypedAgainGetsItsAnswerAgain() async {
        let model = await refusingModel()
        await type("123456", "12345", into: model)
        #expect(model.error == nil)
        model.code = "123456"
        let hasAnswer = await model.codeChanged()
        #expect(hasAnswer)
        #expect(model.isCodeWrong)
        #expect(await checks.count == 1)
    }

    @Test func aCodeThatCouldNotBeCheckedIsNotCalledRefused() async {
        let model = await sentModel(code: "")
        await auth.fail(with: URLError(.notConnectedToInternet))
        await type("123456", into: model)
        // Away with the offline message, as a resend that works would take it, without one here.
        model.error = nil
        await type("12345", into: model)
        model.code = "123456"
        let hasAnswer = await model.codeChanged()
        #expect(!hasAnswer)
        #expect(model.error == nil)
        #expect(await checks.count == 1)
    }

    @Test func aCorrectedDigitIsChecked() async {
        let model = await refusingModel()
        await type("123456", "12345", "123457", into: model)
        #expect(await checks == [.verify("a@b.co", "123456"), .verify("a@b.co", "123457")])
    }

    @Test func theButtonTriesTheSameCodeAgain() async {
        let model = await refusingModel()
        await type("123456", into: model)
        await model.verify()
        #expect(await checks.count == 2)
    }

    @Test func aCodeTriedByTheButtonIsNotTriedAgainByItself() async {
        let model = await refusingModel()
        model.code = "123456"
        await model.verify()
        await model.codeChanged()
        #expect(await checks.count == 1)
    }

    @Test(arguments: [true, false])
    func typingAndTappingAtOnceChecksOnce(buttonFirst: Bool) async {
        let model = await refusingModel()
        model.code = "123456"
        await auth.hold()
        // Both are queued before either runs, as a keystroke and a tap would be.
        let typing = { Task { _ = await model.codeChanged() } }
        let tapping = { Task { await model.verify() } }
        let both = buttonFirst ? [tapping(), typing()] : [typing(), tapping()]
        await auth.waitForCall(count: 2)
        await auth.release()
        for task in both { await task.value }
        #expect(await checks.count == 1)
    }

    @Test func nothingIsCheckedWhileBusy() async {
        let model = await sentModel(code: "")
        await auth.hold()
        let resend = Task { await model.sendCode() }
        await auth.waitForCall(count: 2)
        await type("123456", into: model)
        await auth.release()
        await resend.value
        #expect(await checks.isEmpty)
    }

    @Test func aNewCodeForgetsTheLastOneTried() async {
        let model = await refusingModel()
        await type("123456", into: model)
        await auth.succeed()
        await model.sendCode()
        await auth.fail(with: ServiceError.emailCodeDoesNotWork)
        await type("123456", into: model)
        #expect(await checks.count == 2)
    }

    @Test func aFailedResendForgetsNothing() async {
        let model = await refusingModel()
        await type("123456", into: model)
        await model.sendCode()
        await type("123 456", into: model)
        #expect(await checks.count == 1)
    }

    @Test func aDifferentEmailForgetsTheLastCodeTried() async {
        let model = await refusingModel()
        await type("123456", into: model)
        model.useDifferentEmail()
        await auth.succeed()
        await model.sendCode()
        await type("123456", into: model)
        #expect(await checks.count == 2)
    }

    @Test func theStartOfACheckIsReportedOnce() async {
        let model = await refusingModel()
        var started = 0
        model.code = "12345"
        await model.verify { started += 1 }
        await model.codeChanged { started += 1 }
        #expect(started == 0)
        model.code = "123456"
        await model.codeChanged { started += 1 }
        await model.codeChanged { started += 1 }
        #expect(started == 1)
    }

    // MARK: What is happening

    @Test func sendingAndCheckingAreShown() async {
        let model = model()
        #expect(model.progress == nil)

        await auth.hold()
        let send = Task { await model.sendCode() }
        await auth.waitForCall()
        #expect(model.progress == .sendingCode)
        await auth.release()
        await send.value
        #expect(model.progress == nil)

        await auth.hold()
        let resend = Task { await model.sendCode() }
        await auth.waitForCall(count: 2)
        #expect(model.progress == .sendingNewCode)
        await auth.release()
        await resend.value

        model.code = "123456"
        await auth.hold()
        let check = Task { await model.verify() }
        await auth.waitForCall(count: 3)
        #expect(model.progress == .checkingCode)
        await auth.release()
        await check.value
        // Until the root view takes over.
        #expect(model.progress == .checkingCode)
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
        model.prepareApple(request, buttonScheme: .light)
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
        model.prepareApple(first, buttonScheme: .light)
        model.prepareApple(second, buttonScheme: .light)
        #expect(first.nonce != nil)
        #expect(first.nonce != second.nonce)
    }

    @Test func theAppleButtonIsNotRemadeWhileItsRequestIsOpen() async {
        let model = model()
        #expect(model.appleButtonScheme(for: .dark) == .dark)
        model.prepareApple(appleRequest(), buttonScheme: .light)
        #expect(model.appleButtonScheme(for: .dark) == .light)
        await model.finishApple(.failure(ASAuthorizationError(.canceled)))
        #expect(model.appleButtonScheme(for: .dark) == .dark)
    }

    @Test func theAppleButtonStaysUntilSupabaseHasAnswered() async {
        await auth.fail(with: URLError(.notConnectedToInternet))
        await auth.hold()
        let model = model()
        model.prepareApple(appleRequest(), buttonScheme: .dark)
        let apple = Task { await model.finishApple(identityToken: Data("token".utf8)) }
        await auth.waitForCall()
        #expect(model.appleButtonScheme(for: .light) == .dark)
        await auth.release()
        await apple.value
        #expect(model.appleButtonScheme(for: .light) == .light)
    }

    @Test func aMissingAppleTokenIsUnexpected() async {
        let model = model()
        model.prepareApple(appleRequest(), buttonScheme: .light)
        await model.finishApple(identityToken: nil)
        #expect(model.error == "Something went wrong. Try again.")
        #expect(!model.isBusy)
        #expect(await auth.calls.isEmpty)
    }

    @Test func cancellingAppleSaysNothing() async {
        let model = model()
        model.prepareApple(appleRequest(), buttonScheme: .light)
        #expect(model.isBusy)
        await model.finishApple(.failure(ASAuthorizationError(.canceled)))
        #expect(model.error == nil)
        #expect(!model.isBusy)
    }

    @Test func anotherAppleFailureIsExplained() async {
        let model = model()
        model.prepareApple(appleRequest(), buttonScheme: .light)
        await model.finishApple(.failure(ASAuthorizationError(.failed)))
        #expect(model.error == "Something went wrong. Try again.")
        #expect(!model.isBusy)
    }

    @Test func aRefusedAppleSignInIsExplained() async {
        await auth.fail(with: URLError(.notConnectedToInternet))
        let model = model()
        model.prepareApple(appleRequest(), buttonScheme: .light)
        await model.finishApple(identityToken: Data("token".utf8))
        #expect(model.error == ServiceError.offline.message)
        #expect(!model.isBusy)
    }

    @Test func noEmailCodeWhileAppleIsInFlight() async {
        let model = model()
        model.prepareApple(appleRequest(), buttonScheme: .light)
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
    func succeed() { failure = nil }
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
