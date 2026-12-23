import SwiftUI

/// The words of a middle step: its question, what the answer is for, the answers, and "Next".
struct SetupQuestion<Answers: View>: View {
    private let title: String
    private let hint: String?
    private let model: SetupModel
    private let answers: Answers

    init(_ title: String, hint: String? = nil, model: SetupModel, @ViewBuilder answers: () -> Answers) {
        self.title = title
        self.hint = hint
        self.model = model
        self.answers = answers()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScreenTitle(title, font: .questionRubik)
            if let hint {
                StepHint(hint)
                    .padding(.top, Space.s)
            }
            answers
                .padding(.top, Space.l)
            Spacer(minLength: Space.xl)
            PrimaryButton("Next", isEnabled: model.canContinue) { model.next() }
        }
    }
}
