import SwiftUI

/// Asks the signed-in adult which person in the family they are, any time after they joined. It closes
/// once the household says they are the one they tapped.
struct ChooseMeSheet: View {
    @State private var model: WhichIsYouModel
    /// For the places.
    @State private var width: CGFloat = 0
    /// Of any adult's name, as it is drawn.
    @State private var widestWord: CGFloat = 0
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.dismiss) private var dismiss

    init(app: AppModel) {
        _model = State(initialValue: WhichIsYouModel(app: app))
    }

    var body: some View {
        FittedSheet(error: error) {
            ScreenTitle("Which of these is you?", font: .questionRubik)
            Group {
                switch model.list {
                case .loading:
                    ProgressView()
                        .tint(Palette.ink)
                        .accessibilityLabel("Loading")
                        .frame(maxWidth: .infinity, minHeight: 200)
                case .failed(let why):
                    ErrorNote(why)
                    PrimaryButton("Try again", action: load)
                        .padding(.top, Space.xl)
                case .loaded(let adults):
                    places(for: adults)
                    if let error = model.error {
                        ErrorNote(error)
                            .padding(.top, Space.xl)
                    }
                }
            }
            .padding(.top, Space.l)
        }
        .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 - 2 * Space.xl }
        .task { await read() }
        .onChange(of: model.isLinked) {
            if $1 { dismiss() }
        }
    }

    private var error: String? {
        if case .failed(let why) = model.list { why } else { model.error }
    }

    private func places(for adults: [MemberSummary]) -> some View {
        let gap: CGFloat = 20
        let twoAcross: PlaceSetting.Size = width < 2 * PlaceSetting.Size.phone.width + gap ? .narrow : .phone
        // As on the screen after joining: a name is never made smaller, or broken where it need not be.
        let isColumn = typeSize.isAccessibilitySize || widestWord > twoAcross.width
            || width < 2 * twoAcross.width + gap
        return AdultPlaces(adults: adults, model: model, size: isColumn ? .phone : twoAcross, isColumn: isColumn)
            .frame(maxWidth: .infinity, alignment: isColumn ? .leading : .center)
            .background {
                PlaceSetting.WidestWord(names: adults.map(\.name), size: twoAcross)
                    .hidden()
                    .onGeometryChange(for: CGFloat.self, of: \.size.width) { widestWord = $0 }
            }
    }

    private func load() {
        Task { await read() }
    }

    private func read() async {
        await model.load()
        announce(error)
    }
}

#if DEBUG
#Preview {
    if let app = offlineModel(arguments: ["-signedIn", "family"]) {
        Color.clear.sheet(isPresented: .constant(true)) { ChooseMeSheet(app: app) }
    }
}
#endif
