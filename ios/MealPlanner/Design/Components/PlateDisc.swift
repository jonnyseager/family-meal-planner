import SwiftUI

/// Someone's plate: their initial on their colour, in a white rim. `index` is their place in the
/// family and `diameter` is of the coloured circle. The rim is outside it.
struct PlateDisc: View {
    /// How far the rim goes past the coloured circle, all round.
    nonisolated static let ring: CGFloat = 7

    private let name: String
    private let index: Int
    private let diameter: CGFloat
    private let isBusy: Bool
    private let isEmpty: Bool

    /// `isEmpty` is the mark a plate leaves when someone is out: a dashed outline, as wide as the plate.
    init(name: String, index: Int, diameter: CGFloat, isBusy: Bool = false, isEmpty: Bool = false) {
        self.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        self.index = index
        self.diameter = diameter
        self.isBusy = isBusy
        self.isEmpty = isEmpty
    }

    var body: some View {
        let colour = PersonChip.colourIndex(for: index)
        let onPlate = isEmpty ? Palette.ink : Palette.onPerson(colour)
        Circle()
            .fill(isEmpty ? .clear : Palette.people[colour])
            .frame(width: diameter, height: diameter)
            .overlay {
                if isBusy {
                    ProgressView()
                        .controlSize(.large)
                        .tint(onPlate)
                } else {
                    initial
                        .foregroundStyle(onPlate)
                }
            }
            .padding(Self.ring)
            .background {
                if isEmpty {
                    DashedCircle()
                } else {
                    Circle()
                        .fill(Palette.plateRing)
                        .tableShadow()
                }
            }
    }

    @ViewBuilder
    private var initial: some View {
        if name.isEmpty {
            Image(systemName: "person.fill")
                .font(.system(size: diameter * 0.4))
        } else {
            Text(name.prefix(1).uppercased())
                .font(.custom("Rubik", fixedSize: diameter * 0.44).weight(.semibold))
        }
    }
}

/// An empty place on the cloth.
struct DashedCircle: View {
    var body: some View {
        Circle()
            .strokeBorder(Palette.ink, style: StrokeStyle(lineWidth: 2.5, dash: [7, 6]))
    }
}

#if DEBUG
#Preview {
    PreviewPair {
        PlateDisc(name: "Sam", index: 0, diameter: 84)
        PlateDisc(name: "", index: 1, diameter: 84)
        PlateDisc(name: "Leo", index: 2, diameter: 84, isEmpty: true)
    }
}
#endif
