import SwiftUI

/// What the screen in front asks of the table behind it.
@Observable @MainActor
final class Table {
    var scene = TableScene.loading
    /// Where words lie straight on the cloth, in the window. No plate goes under them.
    private(set) var words: CGRect?
    /// The view that last said where they are.
    @ObservationIgnored private var wordsOwner: UUID?

    func report(words: CGRect, from owner: UUID) {
        self.words = words
        wordsOwner = owner
    }

    /// Does nothing if another view has reported since: the one going can outlast the one coming.
    func withdrawWords(from owner: UUID) {
        guard wordsOwner == owner else { return }
        words = nil
    }
}

extension View {
    /// Lays the table for this screen, when it is shown and when `scene` changes.
    func tableScene(_ scene: TableScene) -> some View {
        modifier(SetsTableScene(scene: scene))
    }

    /// Keeps the plates from under this view.
    func wordsOnCloth() -> some View {
        modifier(ReportsWords())
    }
}

// The table is optional in both: previews and hosted tests have none.
private struct SetsTableScene: ViewModifier {
    let scene: TableScene
    @Environment(Table.self) private var table: Table?

    func body(content: Content) -> some View {
        content
            .onAppear { table?.scene = scene }
            .onChange(of: scene) { table?.scene = scene }
    }
}

private struct ReportsWords: ViewModifier {
    @Environment(Table.self) private var table: Table?
    @State private var id = UUID()

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { table?.report(words: $0, from: id) }
            .onDisappear { table?.withdrawWords(from: id) }
    }
}
