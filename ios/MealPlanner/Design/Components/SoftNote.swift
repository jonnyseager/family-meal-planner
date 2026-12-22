import SwiftUI

/// A short, calm message on a soft panel.
struct SoftNote: View {
    private let text: String
    private let systemImage: String

    init(_ text: String, systemImage: String) {
        self.text = text
        self.systemImage = systemImage
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.s) {
            Image(systemName: systemImage)
                .foregroundStyle(Palette.brand)
                .accessibilityHidden(true)
            Text(text)
                .foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.calloutText)
        .padding(Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.soft, in: .rect(cornerRadius: Radius.chip))
        .accessibilityElement(children: .combine)
    }
}

#if DEBUG
#Preview {
    PreviewPair {
        SoftNote("Leo is nut-free. Everything today is safe for him.", systemImage: "checkmark.shield")
    }
}
#endif
