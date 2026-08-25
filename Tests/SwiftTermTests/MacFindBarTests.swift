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

    @Test("Modified Tab remains available to system and terminal shortcuts")
    func modifiedTabIsNotClaimed() {
        #expect(TerminalFindBarView.handlesTab(modifiers: []))
        #expect(TerminalFindBarView.handlesTab(modifiers: .shift))
        #expect(!TerminalFindBarView.handlesTab(modifiers: .option))
        #expect(!TerminalFindBarView.handlesTab(modifiers: .control))
        #expect(!TerminalFindBarView.handlesTab(modifiers: .command))
        #expect(!TerminalFindBarView.handlesTab(modifiers: [.shift, .option]))
    }

    @Test("Tab and Shift-Tab visit every find control and wrap")
    func tabOrderIncludesEveryControl() throws {
        let bar = TerminalFindBarView()
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 44),
            styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = bar
        window.layoutIfNeeded()
        // Exercise the post-layout state: AppKit is allowed to recalculate and
        // replace explicit links when this view joins a terminal window.
        window.recalculateKeyViewLoop()
        let controls = bar.keyboardControls
        let search = try #require(controls[0] as? NSSearchField)
        let previous = try #require(controls[1] as? NSButton)
        let next = try #require(controls[2] as? NSButton)
        let close = try #require(controls[3] as? NSButton)
        let tab = try #require(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                windowNumber: window.windowNumber, context: nil, characters: "\t",
                charactersIgnoringModifiers: "\t", isARepeat: false, keyCode: 48))
        let backtab = try #require(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: .shift, timestamp: 0,
                windowNumber: window.windowNumber, context: nil, characters: "\t",
                charactersIgnoringModifiers: "\t", isARepeat: false, keyCode: 48))

        #expect(bar.control(
            search, textView: NSTextView(),
            doCommandBy: #selector(NSResponder.insertTab(_:))))
        #expect(window.firstResponder === previous)
        previous.keyDown(with: tab)
        #expect(window.firstResponder === next)
        next.keyDown(with: tab)
        #expect(window.firstResponder === close)
        close.keyDown(with: tab)
        #expect((window.firstResponder as? NSTextView)?.delegate === search)
        #expect(bar.control(
            search, textView: NSTextView(),
            doCommandBy: #selector(NSResponder.insertBacktab(_:))))
        #expect(window.firstResponder === close)

        bar.updateMatchStatus(index: 0, total: 0)
        #expect(window.makeFirstResponder(search))
        #expect(bar.control(
            search, textView: NSTextView(),
            doCommandBy: #selector(NSResponder.insertTab(_:))))
        #expect(window.firstResponder === close)

        for control in controls {
            #expect(!control.refusesFirstResponder)
        }
    }
}

#endif
