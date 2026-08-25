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

        bar.updateMatchStatus(index: 999, total: 999)
        bar.layoutSubtreeIfNeeded()
        let threeDigitWidth = bar.fittingSize.width

        let expectedWidth = ceil(max(
            ("999 of 999" as NSString).size(
                withAttributes: [.font: TerminalFindBarView.statusFont]).width,
            ("No matches" as NSString).size(
                withAttributes: [.font: TerminalFindBarView.statusFont]).width
        ))
        #expect(TerminalFindBarView.statusWidth == expectedWidth)
        #expect(shortWidth == initialWidth)
        #expect(threeDigitWidth == initialWidth)
    }
}
#endif
