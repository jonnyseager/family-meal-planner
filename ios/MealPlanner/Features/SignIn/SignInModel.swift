import AuthenticationServices
import Observation
import SwiftUI

/// What the sign-in screens show and do. One thing happens at a time.
@Observable @MainActor
final class SignInModel {
    enum Stage { case start, codeSent, verifying }

    /// A call that is being waited for, and what to say about it.
    enum Progress: String {
        case sendingCode = "Sending the code"
        case sendingNewCode = "Sending a new code"
        case checkingCode = "Checking the code"
    }

    static let codeSentLead = "We've sent a 6-digit code to"

    var email = ""
    var code = "" {
        // Editing a refused code takes its message away. The field may write the same text again.
        didSet {
            if code != oldValue, isCodeWrong { error = nil }
        }
    }
    private(set) var stage = Stage.start
    /// Where the code went. The code screen, the check and a new code all use this, not `email`.
    private(set) var sentEmail = ""
    var error: String?
    /// Says that a new code is on its way, which nothing else on the screen would show.
    private(set) var notice: String?

    var isBusy: Bool { stage == .verifying || isSending || isWithApple }

    /// The code on screen has been refused, or is too short to be one. Not so when the check
    /// failed for another reason.
    var isCodeWrong: Bool { error == ServiceError.emailCodeDoesNotWork.message }

    var codeSentSentence: String { "\(Self.codeSentLead) \(sentEmail)." }

    var progress: Progress? {
        if stage == .verifying { return .checkingCode }
        guard isSending else { return nil }
        return stage == .codeSent ? .sendingNewCode : .sendingCode
    }

    private var isSending = false
    private var lastTriedCode: String?
    /// The try at `lastTriedCode` was refused as a wrong code, and had not failed for another reason.
    private var wasLastTryRefused = false
    private var appleButtonSchemeAtRequest = ColorScheme.light
    /// From the tap on the Apple button until Supabase has answered.
    private var isWithApple = false
    private var isExchangingAppleToken = false
    private var rawNonce: String?
    private let auth: AuthServicing

    init(auth: AuthServicing) {
        self.auth = auth
    }

    /// Sends a code to the address. Also sends a new one from the code screen.
    func sendCode() async {
        guard !isBusy else { return }
        let isNewCode = stage == .codeSent
        let address = isNewCode ? sentEmail : email.trimmingCharacters(in: .whitespacesAndNewlines)
        error = nil
        notice = nil
        guard Self.looksLikeEmail(address) else {
            error = "Enter your email address, like name@example.com."
            return
        }
        if !isNewCode { email = address }
        isSending = true
        defer { isSending = false }
        do {
            try await auth.sendEmailCode(to: address)
            sentEmail = address
            lastTriedCode = nil
            if isNewCode {
                // The old code no longer works.
                code = ""
                notice = "We've sent a new code."
            }
            stage = .codeSent
        } catch {
            show(error)
        }
    }

    /// Call as the code is typed, pasted or filled in. Checks it once it is complete, unless those
    /// digits have been tried already: only the button tries the same ones again. On the iPad this
    /// matters, as the first tap outside the pop-up number pad does no more than close it.
    /// Refused digits typed again get the refusal back instead, without a check.
    /// True if there is an answer to announce.
    @discardableResult
    func codeChanged(whenStarted: () -> Void = {}) async -> Bool {
        guard stage == .codeSent, !isBusy, let digits = normaliseEmailCode(code) else { return false }
        if digits == lastTriedCode {
            guard wasLastTryRefused, error == nil else { return false }
            error = ServiceError.emailCodeDoesNotWork.message
            return true
        }
        await verify(whenStarted: whenStarted)
        return true
    }

    /// Checks the code. `whenStarted` is called only if there is a complete one to send off.
    func verify(whenStarted: () -> Void = {}) async {
        guard stage == .codeSent, !isBusy else { return }
        error = nil
        notice = nil
        guard let digits = normaliseEmailCode(code) else {
            error = ServiceError.emailCodeDoesNotWork.message
            return
        }
        stage = .verifying
        lastTriedCode = digits
        wasLastTryRefused = false
        whenStarted()
        do {
            // Stays busy on success: the root view takes over from here.
            try await auth.verifyEmailCode(email: sentEmail, code: digits)
        } catch {
            stage = .codeSent
            show(error)
            wasLastTryRefused = isCodeWrong
        }
    }

    func useDifferentEmail() {
        guard !isBusy else { return }
        stage = .start
        code = ""
        lastTriedCode = nil
        error = nil
        notice = nil
    }

    /// The appearance to make the Apple button for. It has to be remade to change, and remaking it
    /// while its request is open could lose the reply, so that waits until the request is over.
    func appleButtonScheme(for current: ColorScheme) -> ColorScheme {
        isWithApple ? appleButtonSchemeAtRequest : current
    }

    /// Asks Apple for the email address only, with a nonce used once.
    func prepareApple(_ request: ASAuthorizationAppleIDRequest, buttonScheme: ColorScheme) {
        appleButtonSchemeAtRequest = buttonScheme
        let nonce = AppleNonce.random()
        rawNonce = nonce
        request.requestedScopes = [.email]
        request.nonce = AppleNonce.sha256(nonce)
        isWithApple = true
        error = nil
    }

    func finishApple(_ result: Result<ASAuthorization, Error>) async {
        switch result {
        case .success(let authorization):
            let credential = authorization.credential as? ASAuthorizationAppleIDCredential
            await finishApple(identityToken: credential?.identityToken)
        case .failure(let failure):
            isWithApple = false
            rawNonce = nil
            // Closing Apple's sheet is a choice, not a problem.
            if (failure as? ASAuthorizationError)?.code != .canceled { show(failure) }
        }
    }

    /// The part of `finishApple` that doesn't need an `ASAuthorization`, which tests can't make.
    func finishApple(identityToken: Data?) async {
        guard !isExchangingAppleToken else { return }
        guard let rawNonce, let identityToken, let token = String(data: identityToken, encoding: .utf8) else {
            isWithApple = false
            show(ServiceError.unexpected("no Apple identity token"))
            return
        }
        self.rawNonce = nil
        isExchangingAppleToken = true
        do {
            // Stays busy on success, as `verify` does.
            try await auth.signInWithApple(idToken: token, rawNonce: rawNonce)
        } catch {
            isWithApple = false
            isExchangingAppleToken = false
            show(error)
        }
    }

    private func show(_ failure: Error) {
        guard !(failure is CancellationError) else { return }
        error = ServiceError.from(failure).message
    }

    /// Only catches slips. The code arriving is the real test.
    private static func looksLikeEmail(_ address: String) -> Bool {
        let parts = address.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2, !parts[0].isEmpty, !address.contains(where: \.isWhitespace) else { return false }
        let labels = parts[1].split(separator: ".", omittingEmptySubsequences: false)
        return labels.count > 1 && labels.allSatisfy { !$0.isEmpty }
    }
}
