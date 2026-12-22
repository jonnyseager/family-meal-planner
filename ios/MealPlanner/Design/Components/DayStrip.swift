import SwiftUI

/// The days of the week, one of them selected.
struct DayStrip: View {
    private let days: [Date]
    @Binding private var selected: Date
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let locale = Locale(identifier: "en_GB")

    init(days: [Date], selected: Binding<Date>) {
        self.days = days
        _selected = selected
    }

    var body: some View {
        // Seven equal columns, or wrapping rows at accessibility sizes.
        let wraps = dynamicTypeSize.isAccessibilitySize
        let layout = wraps
            ? AnyLayout(FlowLayout())
            : AnyLayout(HStackLayout(spacing: Space.xs))
        layout {
            ForEach(days, id: \.self) { day in
                button(for: day, wraps: wraps)
            }
        }
        .animation(Motion.spring(reduceMotion), value: selected)
    }

    private func button(for day: Date, wraps: Bool) -> some View {
        let isSelected = Calendar.current.isDate(day, inSameDayAs: selected)
        let style = Date.FormatStyle(locale: Self.locale)
        return Button {
            selected = day
        } label: {
            VStack(spacing: Space.xs) {
                Text(day.formatted(style.weekday(.abbreviated)))
                    .font(.captionText)
                    .foregroundStyle(isSelected ? Palette.onBrand : Palette.mute)
                Text(day.formatted(style.day()))
                    .font(.figure)
                    .foregroundStyle(isSelected ? Palette.onBrand : Palette.ink)
            }
            .lineLimit(1)
            .padding(.horizontal, wraps ? Space.m : 0)
            .padding(.vertical, Space.s)
            .frame(maxWidth: wraps ? nil : .infinity, minHeight: 58)
            .background(isSelected ? Palette.brand : Palette.card, in: .rect(cornerRadius: Radius.chip))
            .contentShape(.rect(cornerRadius: Radius.chip))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(day.formatted(style.weekday(.wide).day().month(.wide)))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

#if DEBUG
#Preview {
    @Previewable @State var selected = Date.now
    PreviewPair {
        DayStrip(days: (0..<7).map { Date.now.addingTimeInterval(Double($0) * 86_400) }, selected: $selected)
    }
}
#endif
