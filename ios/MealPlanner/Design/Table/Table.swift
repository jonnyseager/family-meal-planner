import SwiftUI

/// What the screen in front asks of the table behind it.
@Observable @MainActor
final class Table {
    var scene = TableScene.loading
    /// Where words lie straight on the cloth, in the window. No plate goes under them.
    var words: CGRect?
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

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { table?.words = $0 }
            .onDisappear { table?.words = nil }
    }
}
