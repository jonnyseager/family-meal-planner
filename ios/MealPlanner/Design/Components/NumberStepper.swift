import SwiftUI

/// A labelled number with minus and plus buttons.
struct NumberStepper: View {
    enum Style: CaseIterable {
        /// On one line: the label, then the number between its buttons.
        case row
        /// The number on its own, very large, between larger buttons. Its label is only spoken.
        case large
    }

    @Binding private var value: Int
    private let range: ClosedRange<Int>
    private let step: Int
    private let label: String
    private let spokenLabel: String
    private let person: FamilyPerson?
    private let style: Style
    private let format: (Int) -> String
    @ScaledMetric private var buttonSize: CGFloat

    /// `spokenLabel` is what VoiceOver says, when `label` needs what is round it to make sense.
    /// `person` is whose number it is: their initial goes before the label.
    init(
        value: Binding<Int>,
        range: ClosedRange<Int>,
        step: Int = 1,
        label: String,
        spokenLabel: String? = nil,
        person: FamilyPerson? = nil,
        style: Style = .row,
        format: @escaping (Int) -> String = { "\($0)" }
    ) {
        _value = value
        self.range = range
        self.step = step
        self.label = label
        self.spokenLabel = spokenLabel ?? label
        self.person = person
        self.style = style
        self.format = format
        _buttonSize = ScaledMetric(wrappedValue: style == .large ? 56 : 44)
    }

    var body: some View {
        Group {
            switch style {
            case .row: row
            case .large: large
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenLabel)
        .accessibilityValue(format(value))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: change(by: step)
            case .decrement: change(by: -step)
            @unknown default: break
            }
        }
    }

    /// Never past either end, whatever it started at.
    static func stepped(_ value: Int, by amount: Int, in range: ClosedRange<Int>) -> Int {
        min(max(value + amount, range.lowerBound), range.upperBound)
    }

    /// Large enough to tap in the smallest text, and not so large in the largest that the number
    /// has no room.
    static func buttonSize(scaled: CGFloat) -> CGFloat {
        min(max(scaled, 44), 64)
    }

    // MARK: On one line

    private var row: some View {
        // One line if it fits, otherwise the label goes above the controls.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Space.m) {
                title
                Spacer(minLength: Space.m)
                controls
            }
            VStack(alignment: .leading, spacing: Space.s) {
                title.fixedSize(horizontal: false, vertical: true)
                controls
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var title: some View {
        HStack(spacing: Space.m) {
            if let person { PersonChip(name: person.name, index: person.index, diameter: 38) }
            Text(label)
                .font(person == nil ? .bodyText : .titleRubik)
                .foregroundStyle(Palette.ink)
        }
    }

    private var controls: some View {
        HStack(spacing: Space.s) {
            minus
            Text(format(value))
                .font(.figure)
                .monospacedDigit()
                .foregroundStyle(Palette.ink)
                .frame(minWidth: 44)
            plus
        }
    }

    // MARK: Large

    private var large: some View {
        // The number goes above its buttons when it has no room between them.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Space.s) {
                minus
                figure
                    .frame(maxWidth: .infinity)
                plus
            }
            VStack(spacing: Space.s) {
                figure
                    // Only for the longest number in the largest text on the narrowest iPhone.
                    .minimumScaleFactor(0.5)
                HStack {
                    minus
                    Spacer()
                    plus
                }
            }
        }
    }

    /// As wide as the longest number, so that the buttons stay under a finger that taps on.
    private var figure: some View {
        Text(format(range.upperBound))
            .hidden()
            .overlay {
                Text(format(value))
            }
            .font(.largeFigure)
            .monospacedDigit()
            .lineLimit(1)
            .foregroundStyle(Palette.ink)
    }

    // MARK: Buttons

    private var minus: some View { button("minus", by: -step, isEnabled: value > range.lowerBound) }
    private var plus: some View { button("plus", by: step, isEnabled: value < range.upperBound) }

    private func button(_ symbol: String, by amount: Int, isEnabled: Bool) -> some View {
        let size = Self.buttonSize(scaled: buttonSize)
        return Button {
            change(by: amount)
        } label: {
            Image(systemName: symbol)
                .font(.bodyText.weight(.semibold))
                .foregroundStyle(Palette.ink)
                .frame(width: size, height: size)
                .background(Palette.soft, in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.4)
    }

    private func change(by amount: Int) {
        let new = Self.stepped(value, by: amount, in: range)
        guard new != value else { return }
        value = new
        Haptics.tap()
    }
}

#if DEBUG
#Preview {
    @Previewable @State var budget = 110
    @Previewable @State var snacks = 1
    PreviewPair {
        NumberStepper(value: $budget, range: 10...500, step: 5, label: "Weekly budget") { "£\($0)" }
        NumberStepper(
            value: $snacks, range: 0...3, label: "Leo", spokenLabel: "Snacks a day for Leo",
            person: FamilyPerson(name: "Leo", index: 2)
        )
        NumberStepper(value: $budget, range: 10...500, step: 5, label: "Weekly budget", style: .large) { "£\($0)" }
    }
}
#endif
