//
//  TerminalViewSearch.swift
//  SwiftTerm
//
//  Search integration for TerminalView.
//

#if os(macOS) || os(iOS) || os(visionOS)
import Foundation

extension TerminalView {
    /// Finds and highlights the next match for `term`, and optionally scrolls it into view.
    /// - Parameters:
    ///   - term: The search term.
    ///   - options: Search options (case sensitivity, regex, whole word).
    ///   - scrollToResult: Whether to scroll the result into view.
    /// - Returns: `true` if a match was found.
    @discardableResult
    public func findNext (_ term: String, options: SearchOptions = SearchOptions(), scrollToResult: Bool = true) -> Bool {
        guard let search = search else {
            return false
        }

        if let result = search.findNext(term: term, options: options) {
            _ = search.updateHighlights(term: term, options: options, selectFirst: false)
            return applySearchResult(result, scrollToResult: scrollToResult)
        }

        _ = search.updateHighlights(term: term, options: options, selectFirst: false)
        redrawSearchHighlights()
        return false
    }

    /// Finds and highlights the previous match for `term`, and optionally scrolls it into view.
    /// - Parameters:
    ///   - term: The search term.
    ///   - options: Search options (case sensitivity, regex, whole word).
    ///   - scrollToResult: Whether to scroll the result into view.
    /// - Returns: `true` if a match was found.
    @discardableResult
    public func findPrevious (_ term: String, options: SearchOptions = SearchOptions(), scrollToResult: Bool = true) -> Bool {
        guard let search = search else {
            return false
        }

        if let result = search.findPrevious(term: term, options: options) {
            _ = search.updateHighlights(term: term, options: options, selectFirst: false)
            return applySearchResult(result, scrollToResult: scrollToResult)
        }

        _ = search.updateHighlights(term: term, options: options, selectFirst: false)
        redrawSearchHighlights()
        return false
    }


    /// Position of the current match among all matches for `term`: a 1-based
    /// `index` (0 when there is no current match) and the `total` match count.
    /// Drives a "2/14" style counter in a search UI.
    public func searchMatchSummary (_ term: String, options: SearchOptions = SearchOptions(), limit: Int = Int.max) -> (index: Int, total: Int) {
        guard let search = search else {
            return (0, 0)
        }
        if limit == Int.max {
            return search.matchSummary(term: term, options: options)
        }
        let all = search.findAll(term: term, options: options, limit: limit)
        guard let last = search.lastResult,
              let i = all.firstIndex(where: { $0.row == last.row && $0.col == last.col }) else {
            return (0, all.count)
        }
        return (i + 1, all.count)
    }

    /// Clears the current search state and highlights without changing user selection.
    public func clearSearch () {
        search?.reset()
        redrawSearchHighlights()
    }

    private func applySearchResult (_ result: SearchResult, scrollToResult: Bool) -> Bool {
        if scrollToResult { scrollToReveal(row: result.row) }
        redrawSearchHighlights()
        return true
    }

    func redrawSearchHighlights () {
#if os(macOS)
        needsDisplay = true
        let buffer = terminal.displayBuffer
        if !buffer.lines.isEmpty {
            let first = buffer.yDisp
            let last = min(buffer.lines.count - 1, first + buffer.rows - 1)
            if first <= last { metalDirtyRange = first...last }
        }
        requestMetalDisplay()
#else
        setNeedsDisplay(bounds)
#endif
    }

    func scrollToReveal (row: Int) {
        let displayBuffer = terminal.displayBuffer
        let rows = displayBuffer.rows
        guard rows > 0 else {
            return
        }
        if terminal.isDisplayBufferAlternate {
            return
        }

        let upperVisible = displayBuffer.yDisp
        let lowerVisible = displayBuffer.yDisp + rows - 1
        if row >= upperVisible && row <= lowerVisible {
            return
        }

        let maxScrollback = max(0, displayBuffer.lines.count - rows)
        var target = row - rows / 2
        if target < 0 {
            target = 0
        }
        if target > maxScrollback {
            target = maxScrollback
        }
        scrollTo(row: target)
    }
}
#endif
