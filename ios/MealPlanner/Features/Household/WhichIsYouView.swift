import SwiftUI

/// Asks an adult who has just joined which person in the family they are.
struct WhichIsYouView: View {
    @State private var model: WhichIsYouModel

    init(app: AppModel) {
        _model = State(initialValue: WhichIsYouModel(app: app))
    }

    var body: some View {
        CentredScreen {
            ScreenTitle("Which of these is you?")

            switch model.list {
            case .loading:
                ProgressView()
                    .tint(Palette.mute)
                    .accessibilityLabel("Loading")
                    .frame(maxWidth: .infinity, minHeight: 50)
            case .failed(let message):
                ErrorNote(message)
                PrimaryButton("Try again", action: load)
            case .loaded(let adults):
                VStack(spacing: Space.s) {
                    ForEach(adults) { row($0) }
                }
                ErrorNote(model.error)
            }

            TextLink("I'm not on the list", isEnabled: model.pickingID == nil) {
                model.notOnList()
            }
        }
        .task {
            await model.load()
            announceFailure()
        }
    }

    private func row(_ member: MemberSummary) -> some View {
        Button {
            Task {
                await model.pick(member)
                announce(model.error)
            }
        } label: {
            HStack(spacing: Space.m) {
                PersonChip(name: member.name, index: member.position)
                Text(member.name)
                    .font(.bodyText)
                    .foregroundStyle(Palette.ink)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, Space.l)
            .padding(.vertical, Space.m)
            .frame(minHeight: 50)
            .showingProgress(model.pickingID == member.id)
            .background(Palette.card, in: .rect(cornerRadius: Radius.chip))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.chip)
                    .strokeBorder(Palette.line)
            }
            .contentShape(.rect(cornerRadius: Radius.chip))
        }
        .buttonStyle(.plain)
        .disabled(model.pickingID != nil)
        // The name once, not the initial's and then the text's.
        .accessibilityLabel(model.label(for: member))
    }

    private func load() {
        Task {
            await model.load()
            announceFailure()
        }
    }

    private func announceFailure() {
        if case .failed(let message) = model.list { announce(message) }
    }
}
