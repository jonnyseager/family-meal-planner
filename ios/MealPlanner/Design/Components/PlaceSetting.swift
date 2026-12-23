import SwiftUI

/// One adult's place at the table: a round setting in their colour, with their name. Below the
/// setting, or beside a smaller one at accessibility text sizes. `index` is their place in the
/// family, `isCard` whether the window is wide.
struct PlaceSetting: View {
    let name: String
    let index: Int
    let isBusy: Bool
    var isCard = false
    @Environment(\.dynamicTypeSize) private var typeSize

    /// The plate's rim, drawn outside the coloured circle.
    private static let ring: CGFloat = 7

    var body: some View {
        if typeSize.isAccessibilitySize {
            HStack(spacing: Space.l) {
                setting(diameter: 120)
                label
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            // 16 below the coloured circle.
            VStack(spacing: Space.l - Self.ring) {
                setting(diameter: isCard ? 176 : 136)
                label
                    .multilineTextAlignment(.center)
            }
            // A little wider than the circle, so that two names never meet.
            .frame(width: isCard ? 212 : 156)
        }
    }

    private func setting(diameter: CGFloat) -> some View {
        let colour = PersonChip.colourIndex(for: index)
        return Circle()
            .fill(Palette.people[colour])
            .frame(width: diameter, height: diameter)
            .overlay {
                if isBusy {
                    ProgressView()
                        .controlSize(.large)
                        .tint(Palette.onPerson(colour))
                } else {
                    Text(name.prefix(1).uppercased())
                        .font(.custom("Rubik", fixedSize: diameter * 0.44).weight(.semibold))
                        .foregroundStyle(Palette.onPerson(colour))
                }
            }
            .padding(Self.ring)
            .background {
                Circle()
                    .fill(Palette.plateRing)
                    .tableShadow()
            }
    }

    private var label: some View {
        Text(name)
            .font(.custom("Rubik", size: isCard ? 26 : 22, relativeTo: .title).weight(.semibold))
            .foregroundStyle(Palette.ink)
            .fixedSize(horizontal: false, vertical: true)
    }
}

#if DEBUG
#Preview {
    PreviewPair {
        PlaceSetting(name: "Sam", index: 0, isBusy: false)
        PlaceSetting(name: "Alex", index: 1, isBusy: true)
    }
}
#endif
