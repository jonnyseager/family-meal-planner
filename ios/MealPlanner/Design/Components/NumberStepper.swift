import SwiftUI

/// A labelled number with minus and plus buttons.
struct NumberStepper: View {
    @Binding private var value: Int
    private let range: ClosedRange<Int>
    private let step: Int
    private let label: String
    private let format: (Int) -> String
    @ScaledMetric private var buttonSize: CGFloat = 44

    init(
        value: Binding<Int>,
        range: ClosedRange<Int>,
        step: Int = 1,
        label: String,
        format: @escaping (Int) -> String = { "\($0)" }
    ) {
        _value = value
        self.range = range
        self.step = step
        self.label = label
        self.format = format
    }

    var body: some View {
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
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(format(value))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: change(by: step)
            case .decrement: change(by: -step)
            @unknown default: break
            }
        }
    }

    private var title: some View {
        Text(label)
            .font(.bodyText)
            .foregroundStyle(Palette.ink)
    }

    private var controls: some View {
        HStack(spacing: Space.s) {
            button("minus", by: -step, isEnabled: value > range.lowerBound)
            Text(format(value))
                .font(.figure)
                .monospacedDigit()
                .foregroundStyle(Palette.ink)
                .frame(minWidth: 44)
            button("plus", by: step, isEnabled: value < range.upperBound)
        }
    }

    private func button(_ symbol: String, by amount: Int, isEnabled: Bool) -> some View {
        let size = min(buttonSize, 64)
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
        let new = min(max(value + amount, range.lowerBound), range.upperBound)
        guard new != value else { return }
        value = new
        Haptics.tap()
    }
}

#if DEBUG
#Preview {
    @Previewable @State var budget = 110
    PreviewPair {
        NumberStepper(value: $budget, range: 10...500, step: 5, label: "Weekly budget") { "£\($0)" }
    }
}
#endif
