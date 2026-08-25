#if os(macOS)
import AppKit
import Testing

@testable import SwiftTerm

@Suite("Mac find bar")
@MainActor
struct MacFindBarTests {
    @Test("Match counts have reserved width")
    func matchCountDoesNotMoveSearchField() {
        let bar = TerminalFindBarView()
        bar.layoutSubtreeIfNeeded()
        let initialWidth = bar.fittingSize.width

        bar.updateMatchStatus(index: 1, total: 3)
        bar.layoutSubtreeIfNeeded()
        let shortWidth = bar.fittingSize.width

        bar.updateMatchStatus(index: 987_654, total: 1_234_567)
        bar.layoutSubtreeIfNeeded()
        let longWidth = bar.fittingSize.width

        #expect(TerminalFindBarView.statusWidth == 92)
        #expect(shortWidth == initialWidth)
        #expect(longWidth == initialWidth)
    }
}
#endif
