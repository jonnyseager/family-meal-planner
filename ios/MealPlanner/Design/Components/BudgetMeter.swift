import SwiftUI

/// What has been spent against the week's budget.
struct BudgetMeter: View {
    private let spent: Decimal
    private let budget: Decimal
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(spent: Decimal, budget: Decimal) {
        self.spent = spent
        self.budget = budget
    }

    /// How full the bar is, from 0 to 1. With no budget, any spend fills it.
    nonisolated static func fraction(spent: Decimal, budget: Decimal) -> Double {
        let spent = NSDecimalNumber(decimal: spent).doubleValue
        let budget = NSDecimalNumber(decimal: budget).doubleValue
        guard budget > 0 else { return spent > 0 ? 1 : 0 }
        return min(max(spent / budget, 0), 1)
    }

    var isOver: Bool { spent > budget }

    var body: some View {
        let fraction = Self.fraction(spent: spent, budget: budget)
        VStack(alignment: .leading, spacing: Space.s) {
            Text("\(amount) of \(Self.pounds(budget))")
                .font(.calloutText)
                .foregroundStyle(Palette.mute)
            Capsule()
                .fill(Palette.track)
                .frame(height: 8)
                .overlay(alignment: .leading) {
                    GeometryReader { proxy in
                        Capsule()
                            .fill(isOver ? Palette.danger : Palette.brand)
                            .frame(width: proxy.size.width * fraction)
                    }
                }
                .animation(Motion.spring(reduceMotion), value: fraction)
            if isOver {
                Text(overText)
                    .font(.calloutText)
                    .foregroundStyle(Palette.danger)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Budget")
        .accessibilityValue(spoken)
    }

    private var amount: Text {
        Text(Self.pounds(spent))
            .font(.figure)
            .foregroundStyle(isOver ? Palette.danger : Palette.ink)
    }

    private var overText: String { "\(Self.pounds(spent - budget)) over" }

    private var spoken: String {
        let total = "\(Self.pounds(spent)) of \(Self.pounds(budget))"
        return isOver ? "\(total), \(overText)" : total
    }

    /// Whole pounds without pence, otherwise two decimal places.
    private static func pounds(_ value: Decimal) -> String {
        var source = value
        var whole = Decimal()
        NSDecimalRound(&whole, &source, 0, .plain)
        return value.formatted(
            .currency(code: "GBP")
                .precision(.fractionLength(whole == value ? 0 : 2))
                .locale(Locale(identifier: "en_GB"))
        )
    }
}

#if DEBUG
#Preview {
    PreviewPair {
        BudgetMeter(spent: 86, budget: 110)
        BudgetMeter(spent: 130, budget: 110)
    }
}
#endif
