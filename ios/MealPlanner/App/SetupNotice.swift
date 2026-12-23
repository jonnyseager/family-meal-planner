/// Something a parent must be told once their setup answers have been thrown away unsent.
/// Only the raw value is stored, never an answer.
enum SetupNotice: String {
    case alreadySetUp, signedOut

    var title: String {
        switch self {
        case .alreadySetUp: "Your family was already set up"
        case .signedOut: "You were signed out"
        }
    }

    var message: String {
        switch self {
        case .alreadySetUp: "We kept those answers, not the ones you just gave. Check everyone's allergies."
        case .signedOut:
            "We cleared the answers you'd given, to keep them private. Sign in again, then check everyone's allergies."
        }
    }
}
