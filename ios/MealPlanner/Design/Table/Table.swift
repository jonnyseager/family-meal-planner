import SwiftUI

/// What the screen in front asks of the table behind it.
@Observable @MainActor
final class Table {
    /// Read from outside: a view asks with `tableScene`.
    private(set) var scene = TableScene.loading
    /// What each view on screen has asked for, in the order they first asked. The last is in force.
    @ObservationIgnored private var scenes: [(owner: UUID, scene: TableScene)] = []
    /// Where words lie straight on the cloth, in the window. No plate goes under them.
    private(set) var words: CGRect?
    /// The view that last said where they are.
    @ObservationIgnored private var wordsOwner: UUID?

    func ask(for scene: TableScene, from owner: UUID) {
        guard !scenes.contains(where: { $0.owner == owner }) else { return change(to: scene, from: owner) }
        scenes.append((owner, scene))
        layLast()
    }

    /// A view that has not asked, or has gone, changes nothing: one on its way out must not come
    /// back in front.
    func change(to scene: TableScene, from owner: UUID) {
        guard let index = scenes.firstIndex(where: { $0.owner == owner }) else { return }
        scenes[index].scene = scene
        layLast()
    }

    func withdrawScene(from owner: UUID) {
        scenes.removeAll { $0.owner == owner }
        layLast()
    }

    /// With none left the table stays as it was, so nothing moves on the way to a screen without one.
    private func layLast() {
        if let last = scenes.last { scene = last.scene }
    }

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
    @State private var id = UUID()

    func body(content: Content) -> some View {
        content
            .onAppear { table?.ask(for: scene, from: id) }
            .onChange(of: scene) { table?.change(to: scene, from: id) }
            .onDisappear { table?.withdrawScene(from: id) }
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
