import SwiftUI

/// One adult's place at the table: a round setting in their colour, with their name. The name is
/// below the setting. In one column, as at accessibility text sizes, it is beside a smaller one,
/// unless a word of it is too wide for the space there. `index` is their place in the family.
struct PlaceSetting: View {
    /// For a narrow window, a phone, or the card of a wide window.
    enum Size {
        case narrow, phone, card

        /// Of the whole place, where two are across.
        var width: CGFloat {
            switch self {
            case .narrow: 134
            case .phone: 156
            case .card: 212
            }
        }
    }

    /// As wide as the widest word in `names`, none of them broken: more than a place's width, and
    /// it would be broken between letters there.
    struct WidestWord: View {
        let names: [String]
        let size: Size

        var body: some View {
            // One word to a line.
            PlaceSetting.name(names.flatMap { $0.split(separator: " ") }.joined(separator: "\n"), size: size)
                .fixedSize()
        }
    }

    let name: String
    let index: Int
    let isBusy: Bool
    var size = Size.phone
    /// The arrangement of one column, at any text size.
    var isBeside = false
    @Environment(\.dynamicTypeSize) private var typeSize

    /// The plate's rim, drawn outside the coloured circle.
    private static let ring: CGFloat = 7

    var body: some View {
        if typeSize.isAccessibilitySize || isBeside {
            // The first of the two that fits, so that a name goes under rather than break a word.
            // A word wider than the whole column is still broken between letters.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Space.l) {
                    setting(diameter: 120)
                    IdealWidthOfLongestWord {
                        // One word to a line, so as wide as the widest.
                        label(name.split(separator: " ").joined(separator: "\n"))
                            .fixedSize()
                            .hidden()
                        label(name)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                // 12 below the ring.
                VStack(alignment: .leading, spacing: Space.m) {
                    setting(diameter: 120)
                    label(name)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        } else {
            // 16 below the coloured circle.
            VStack(spacing: Space.l - Self.ring) {
                setting(diameter: diameter)
                label(name)
                    .multilineTextAlignment(.center)
            }
            // A little wider than the circle, so that two names never meet.
            .frame(width: size.width)
        }
    }

    /// Of the coloured circle, where the name is below it.
    private var diameter: CGFloat {
        switch size {
        case .narrow: 120
        case .phone: 136
        case .card: 176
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

    private func label(_ text: String) -> some View {
        Self.name(text, size: size)
    }

    private static func name(_ text: String, size: Size) -> some View {
        Text(text)
            .font(.custom("Rubik", size: size == .card ? 26 : 22, relativeTo: .title).weight(.semibold))
            .foregroundStyle(Palette.ink)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Takes a hidden, fixed-size copy of the longest word, then the name. The name has whatever width
/// is offered, but asks for no more than that word's, so `ViewThatFits` keeps it where only the
/// word has to fit.
private struct IdealWidthOfLongestWord: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let word = subviews[0].sizeThatFits(.unspecified).width
        let width = max(proposal.width ?? word, word)
        let name = subviews[1].sizeThatFits(ProposedViewSize(width: width, height: nil))
        return CGSize(width: width, height: name.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for subview in subviews {
            subview.place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: nil))
        }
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
