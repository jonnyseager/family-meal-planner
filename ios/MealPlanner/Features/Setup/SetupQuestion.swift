import SwiftUI

/// The words of a step: its question, what the answer is for, the answers, and at the foot the way on.
struct SetupQuestion<Answers: View, Foot: View>: View {
    private let title: String
    private let hint: String?
    private let answers: Answers
    private let foot: Foot

    init(
        _ title: String, hint: String? = nil, @ViewBuilder answers: () -> Answers, @ViewBuilder foot: () -> Foot
    ) {
        self.title = title
        self.hint = hint
        self.answers = answers()
        self.foot = foot()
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
            foot
        }
    }
}

extension SetupQuestion where Foot == NextButton {
    /// One of the middle steps.
    init(_ title: String, hint: String? = nil, model: SetupModel, @ViewBuilder answers: () -> Answers) {
        self.init(title, hint: hint, answers: answers) { NextButton(model: model) }
    }
}

struct NextButton: View {
    let model: SetupModel

    var body: some View {
        PrimaryButton("Next", isEnabled: model.canContinue) { model.next() }
    }
}

/// A row for each person, on one card. As in the lists of the other steps, the largest text has the
/// whole width.
struct FamilyRows<Row: View & Identifiable>: View {
    let rows: [Row]
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize {
            list
        } else {
            list
                .padding(.horizontal, Space.l)
                .background(Palette.card, in: .rect(cornerRadius: Radius.card))
        }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(rows) { row in
                if row.id != rows.first?.id || typeSize.isAccessibilitySize {
                    Rectangle()
                        .fill(Palette.line)
                        .frame(height: 1)
                }
                row
            }
        }
    }
}
