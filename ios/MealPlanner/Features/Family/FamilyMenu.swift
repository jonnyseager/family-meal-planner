import SwiftUI

/// The button at the top right of the Family tab.
struct FamilyMenu: View {
    let leaving: LeavingModel

    var body: some View {
        Menu {
            Button("Sign out", systemImage: "rectangle.portrait.and.arrow.right") {
                leaving.askToSignOut()
            }
            Button("Leave household", systemImage: "door.left.hand.open", role: .destructive) {
                Task { await leaving.askToLeave() }
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.bodyText.weight(.bold))
                .foregroundStyle(Palette.ink)
                .showingProgress(leaving.step != nil)
                .frame(width: 44, height: 44)
                .background {
                    Circle()
                        .fill(Palette.card)
                        .shadow(color: Palette.shadow.opacity(0.16), radius: 6, y: 3)
                }
                .contentShape(.circle)
        }
        .menuStyle(.button)
        .buttonStyle(PressStyle())
        .disabled(leaving.step != nil)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityLabel(leaving.step?.label ?? "Menu")
        .accessibilitySortPriority(ReadingOrder.menu)
    }
}

#if DEBUG
#Preview {
    if let app = offlineModel(arguments: ["-signedIn", "familyme"]) { FamilyMenu(leaving: LeavingModel(app: app)) }
}
#endif
