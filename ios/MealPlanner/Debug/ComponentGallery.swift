#if DEBUG
import SwiftUI

/// Every component with the mockup's content. Launch a Debug build with `-gallery`.
struct ComponentGallery: View {
    @State private var selectedDay: Date
    @State private var vegetarian = true
    @State private var noPork = false
    @State private var nuts = true
    @State private var dairy = false
    @State private var snacks = 1
    @State private var budget = 110
    @State private var code = ""
    @State private var wrongCode = "K7M2PQ"
    @FocusState private var isTypingCode: Bool
    @FocusState private var isTypingWrongCode: Bool
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private static let names = ["Sam", "Alex", "Mia", "Leo"]
    private let family = Self.people(Self.names)
    private let days: [Date]

    init() {
        let monday = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 21))!
        days = (0..<7).map { Calendar.current.date(byAdding: .day, value: $0, to: monday)! }
        _selectedDay = State(initialValue: monday)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                header
                DayStrip(days: days, selected: $selectedDay)
                BudgetMeter(spent: 86, budget: 110)
                SoftNote("Leo is nut-free. Everything today is safe for him.", systemImage: "checkmark.shield")
                meals

                heading("Over budget")
                BudgetMeter(spent: 130, budget: 110)

                heading("Choices")
                FlowLayout {
                    ChoiceChip("Vegetarian", isOn: $vegetarian, tone: .plain)
                    ChoiceChip("No pork", isOn: $noPork, tone: .plain)
                    ChoiceChip("Nuts", isOn: $nuts, tone: .allergy)
                    ChoiceChip("Dairy", isOn: $dairy, tone: .allergy)
                }
                NumberStepper(value: $snacks, range: 0...3, label: "Snacks a day")
                NumberStepper(value: $budget, range: 10...500, step: 5, label: "Weekly budget") { "£\($0)" }
                NumberStepper(
                    value: $snacks, range: 0...3, label: "Leo", spokenLabel: "Snacks a day for Leo",
                    person: FamilyPerson(name: "Leo", index: 2)
                )
                NumberStepper(
                    value: $budget, range: 10...500, step: 5, label: "Weekly budget, large", style: .large
                ) { "£\($0)" }

                heading("Code")
                CodeField(.invite, text: $code, label: "Gallery code", isWrong: false, isFocused: $isTypingCode)
                CodeField(
                    .invite, text: $wrongCode, label: "Gallery wrong code", isWrong: true,
                    isFocused: $isTypingWrongCode
                )

                heading("People")
                HStack(spacing: Space.s) {
                    ForEach(family, id: \.self) { person in
                        PersonChip(name: person.name, index: person.index)
                    }
                }
                // Names repeat to show all eight colours.
                PersonChips(people: Self.people(Self.names + Self.names))

                heading("Places")
                places

                heading("Type")
                type

                heading("Buttons")
                StepDots(count: 5, current: 2)
                    .frame(maxWidth: .infinity)
                PrimaryButton("Plan my week") {}
                PrimaryButton("Join with a code", isOutlined: true) {}
                PrimaryButton("Plan my week", isEnabled: false) {}
                PrimaryButton("Join with a code", isOutlined: true, isEnabled: false) {}
                Text("End of gallery")
                    .font(.captionText)
                    .foregroundStyle(Palette.mute)
                    .frame(maxWidth: .infinity)
                    .accessibilityIdentifier("galleryEnd")
            }
            .padding(Space.l)
            .frame(maxWidth: 600)
            .frame(maxWidth: .infinity)
        }
        // Keeps scrolled content from running under the status bar.
        .clipped()
        .background(Palette.background)
    }

    private static func people(_ names: [String]) -> [FamilyPerson] {
        names.enumerated().map { FamilyPerson(name: $1, index: $0) }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            Text("Monday 21 December")
                .font(.calloutText)
                .foregroundStyle(Palette.mute)
            Text("This week")
                .font(.largeTitleRubik)
                .foregroundStyle(Palette.ink)
            PersonChips(people: family)
        }
    }

    private var meals: some View {
        let tiles = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: Space.m))
            : AnyLayout(HStackLayout(alignment: .top, spacing: Space.m))
        return VStack(spacing: Space.m) {
            tiles {
                MealCard(style: .tile, title: "Porridge with banana", meal: "Breakfast", people: family, imageURL: nil)
                MealCard(style: .tile, title: "Cheese sandwich and an apple", meal: "Lunch", people: [family[2], family[3]], imageURL: nil)
            }
            .fixedSize(horizontal: false, vertical: true)
            MealCard(style: .hero, title: "Chicken and veg traybake", meal: "Dinner", people: family, imageURL: nil)
        }
    }

    /// Two places at a table, one of them being linked.
    private var places: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.l))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 20))
        return layout {
            PlaceSetting(name: "Sam", index: 0, isBusy: false)
            PlaceSetting(name: "Alex", index: 1, isBusy: true)
        }
        .frame(maxWidth: .infinity)
    }

    private var type: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Text("Large title").font(.largeTitleRubik)
            Text("Title").font(.titleRubik)
            Text("Headline").font(.headlineRubik)
            Text("Figure £86").font(.figure)
            Text("Body").font(.bodyText)
            Text("Callout").font(.calloutText)
            Text("Caption").font(.captionText)
        }
        .foregroundStyle(Palette.ink)
    }

    private func heading(_ text: String) -> some View {
        Text(text)
            .font(.titleRubik)
            .foregroundStyle(Palette.ink)
            .padding(.top, Space.s)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Shows preview content in light and in dark.
struct PreviewPair<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            ForEach([ColorScheme.light, .dark], id: \.self) { scheme in
                VStack(spacing: Space.m) { content }
                    .padding(Space.l)
                    .frame(maxWidth: .infinity)
                    .background(Palette.background)
                    .environment(\.colorScheme, scheme)
            }
        }
    }
}

#Preview {
    ComponentGallery()
}
#endif
