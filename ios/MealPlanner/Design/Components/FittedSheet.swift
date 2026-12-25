import SwiftUI

/// What is on a sheet that is as tall as its words. When they are taller than the screen they scroll.
/// iOS draws a sheet that is not full height about a twentieth smaller, so anything to tap on it has to
/// be at least `smallestSheetTarget` tall to come out at 44.
struct FittedSheet<Content: View>: View {
    private let error: String?
    private let content: Content
    @State private var height: CGFloat = 300
    /// The room that the system keeps under it, for the home indicator.
    @State private var roomBelow: CGFloat = 0
    /// An iPad's card keeps the height it began with if its words change while it is still coming up
    /// (iOS 27.3). So it gets a point shorter once it is there, which makes it fit them again.
    @State private var isUp = false

    /// A new `error`, said by an `ErrorNote`, is scrolled into view.
    init(error: String? = nil, @ViewBuilder content: () -> Content) {
        self.error = error
        self.content = content()
    }

    var body: some View {
        ScrollViewReader { scroller in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) { content }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, Space.xl)
                    // Clear of the grabber.
                    .padding(.top, 36)
                    .padding(.bottom, max(0, Space.xl - roomBelow) + (isUp ? 0 : 1))
                    .onGeometryChange(for: CGFloat.self, of: \.size.height) { height = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .onGeometryChange(for: CGFloat.self, of: \.safeAreaInsets.bottom) { roomBelow = $0 }
            .onChange(of: error) {
                guard error != nil else { return }
                // After the layout that puts the note there.
                Task { scroller.scrollTo(ErrorNote.scrollID) }
            }
        }
        .background(WhenUp { isUp = true })
        .presentationDetents([.height(height)])
        // On an iPad it is a card in the middle, which has no detents.
        .presentationSizing(.form.fitted(horizontal: false, vertical: true))
        .presentationDragIndicator(.visible)
        .presentationBackground(Palette.background)
    }
}

/// Says when what it is on has finished coming up. `onAppear` says so as it starts.
private struct WhenUp: UIViewControllerRepresentable {
    let action: () -> Void

    func makeUIViewController(context: Context) -> Controller { Controller(action: action) }
    func updateUIViewController(_ controller: Controller, context: Context) {}

    final class Controller: UIViewController {
        private let action: () -> Void

        init(action: @escaping () -> Void) {
            self.action = action
            super.init(nibName: nil, bundle: nil)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { nil }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            action()
        }
    }
}

/// For what is on a `FittedSheet`.
let smallestSheetTarget: CGFloat = 48
