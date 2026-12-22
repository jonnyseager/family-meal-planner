import AuthenticationServices
import Observation

/// What the sign-in screens show and do. One thing happens at a time.
@Observable @MainActor
final class SignInModel {
    enum Stage { case start, codeSent, verifying }

    var email = ""
    var code = ""
    private(set) var stage = Stage.start
    var error: String?
    /// Says that a new code is on its way, which nothing else on the screen would show.
    private(set) var notice: String?

    var isBusy: Bool { stage == .verifying || isSending || isWithApple }

    private var isSending = false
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
        let address = email.trimmingCharacters(in: .whitespacesAndNewlines)
        error = nil
        notice = nil
        guard Self.looksLikeEmail(address) else {
            error = "Enter your email address, like name@example.com."
            return
        }
        email = address
        isSending = true
        defer { isSending = false }
        do {
            try await auth.sendEmailCode(to: address)
            if stage == .codeSent {
                // The old code no longer works.
                code = ""
                notice = "We've sent a new code."
            }
            stage = .codeSent
        } catch {
            show(error)
        }
    }

    func verify() async {
        guard stage == .codeSent, !isBusy else { return }
        error = nil
        notice = nil
        guard let digits = normaliseEmailCode(code) else {
            error = ServiceError.emailCodeDoesNotWork.message
            return
        }
        stage = .verifying
        do {
            // Stays busy on success: the root view takes over from here.
            try await auth.verifyEmailCode(email: email, code: digits)
        } catch {
            stage = .codeSent
            show(error)
        }
    }

    func useDifferentEmail() {
        guard !isBusy else { return }
        stage = .start
        code = ""
        error = nil
        notice = nil
    }

    /// Asks Apple for the email address only, with a nonce used once.
    func prepareApple(_ request: ASAuthorizationAppleIDRequest) {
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
