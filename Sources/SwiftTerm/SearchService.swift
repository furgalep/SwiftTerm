//
//  SearchService.swift
//  SwiftTerm
//
//  Ported and adapted from the xterm.js search addon infrastructure.
//

import Foundation

final class SearchService {
    private let terminal: Terminal
    private let state = SearchState()
    private let lineCache: SearchLineCache
    private let engine: SearchEngine
    private var lastSelection: SearchSelection?

    private(set) var lastResult: SearchResult?
    private(set) var highlightedResults: [SearchResult] = []
    private var highlightedResultsByRow: [Int: [SearchResult]] = [:]
    private var highlightedResultIndices: [Int: Int] = [:]
    private var highlightedTerm: String?
    private var highlightedOptions: SearchOptions?

    enum HighlightKind { case match, current }

    init (terminal: Terminal) {
        self.terminal = terminal
        let cache = SearchLineCache(terminal: terminal)
        self.lineCache = cache
        self.engine = SearchEngine(terminal: terminal, lineCache: cache)
    }

    /**
     * Invalidates the current search snapshot due to content or size changes.
     * The cache should be invalidated when either the content of the buffer or the buffer dimensions change
     * because the snapshot has direct mappings to buffer line and locations.
    */
    func invalidate (preservingSearchState: Bool = false) {
        lineCache.invalidate()
        // Feeding may happen off the main thread while rendering consumes the
        // current highlight snapshot. Leave that snapshot intact until the
        // debounced main-thread rescan replaces it.
        guard !preservingSearchState else { return }
        highlightedResults = []
        highlightedResultsByRow = [:]
        highlightedResultIndices = [:]
        lastResult = nil
        lastSelection = nil
        highlightedTerm = nil
        highlightedOptions = nil
    }

    func reset () {
        lineCache.invalidate()
        state.reset()
        lastResult = nil
        lastSelection = nil
        highlightedResults = []
        highlightedResultsByRow = [:]
        highlightedResultIndices = [:]
        highlightedTerm = nil
        highlightedOptions = nil
    }

    func updateLastSelection (_ selection: SearchSelection?) {
        lastSelection = selection
    }

    @discardableResult
    func findNext (term: String, options: SearchOptions = SearchOptions()) -> SearchResult? {
        guard state.isValidSearchTerm(term) else {
            lastResult = nil
            lastSelection = nil
            state.reset()
            return nil
        }

        state.lastSearchOptions = options
        if highlightedTerm == term, highlightedOptions == options, !highlightedResults.isEmpty {
            let current = lastResult.flatMap { current in
                highlightedResults.firstIndex { $0.row == current.row && $0.col == current.col }
            } ?? -1
            let result = highlightedResults[(current + 1) % highlightedResults.count]
            state.cachedSearchTerm = term
            lastResult = result
            lastSelection = selection(for: result)
            return result
        }
        let result = engine.findNextWithSelection(term: term, searchOptions: options, cachedSearchTerm: state.cachedSearchTerm, previousSelection: lastSelection)
        state.cachedSearchTerm = term

        lastResult = result
        lastSelection = result.map { selection(for: $0) }
        return result
    }

    @discardableResult
    func findPrevious (term: String, options: SearchOptions = SearchOptions()) -> SearchResult? {
        guard state.isValidSearchTerm(term) else {
            lastResult = nil
            lastSelection = nil
            state.reset()
            return nil
        }

        state.lastSearchOptions = options
        if highlightedTerm == term, highlightedOptions == options, !highlightedResults.isEmpty {
            let current = lastResult.flatMap { current in
                highlightedResults.firstIndex { $0.row == current.row && $0.col == current.col }
            } ?? 0
            let result = highlightedResults[(current - 1 + highlightedResults.count) % highlightedResults.count]
            state.cachedSearchTerm = term
            lastResult = result
            lastSelection = selection(for: result)
            return result
        }
        let result = engine.findPreviousWithSelection(term: term, searchOptions: options, cachedSearchTerm: state.cachedSearchTerm, previousSelection: lastSelection)
        state.cachedSearchTerm = term

        lastResult = result
        lastSelection = result.map { selection(for: $0) }
        return result
    }

    func findAll (term: String, options: SearchOptions = SearchOptions(), limit: Int = Int.max) -> [SearchResult] {
        guard state.isValidSearchTerm(term) else {
            return []
        }

        lineCache.initLinesCache()

        var results: [SearchResult] = []
        var prevResult: SearchResult?
        var result = engine.find(term: term, startRow: 0, startCol: 0, searchOptions: options)

        while let match = result {
            if results.count >= limit {
                break
            }
            if let prevResult, prevResult.row == match.row && prevResult.col == match.col {
                break
            }
            results.append(match)
            prevResult = match

            let nextPosition = advancePosition(from: Position(col: match.col, row: match.row), by: max(match.size, 1))
            result = engine.find(term: term, startRow: nextPosition.row, startCol: nextPosition.col, searchOptions: options)
        }

        return results
    }

    func selectionRange (for result: SearchResult) -> (start: Position, end: Position) {
        let start = Position(col: result.col, row: result.row)
        let end = advancePosition(from: start, by: max(result.size, 0))
        return (start, end)
    }

    private func selection (for result: SearchResult) -> SearchSelection {
        let range = selectionRange(for: result)
        return SearchSelection(start: range.start, end: range.end)
    }

    private func advancePosition (from position: Position, by cells: Int) -> Position {
        guard cells > 0 else {
            return position
        }
        let cols = max(terminal.cols, 1)
        let linearStart = position.row * cols + position.col
        let linearEnd = linearStart + cells
        let newRow = linearEnd / cols
        let newCol = linearEnd % cols
        return Position(col: newCol, row: newRow)
    }

    /// Drops render ranges whose buffer coordinates may be stale while retaining
    /// the current result as the anchor for the next scan.
    func clearHighlightsPreservingCurrentResult() {
        highlightedResults = []
        highlightedResultsByRow = [:]
        highlightedResultIndices = [:]
    }

    func matchSummary(term: String, options: SearchOptions) -> (index: Int, total: Int) {
        guard highlightedTerm == term, highlightedOptions == options else {
            let all = findAll(term: term, options: options)
            guard let current = lastResult,
                  let index = all.firstIndex(where: { $0.row == current.row && $0.col == current.col }) else {
                return (0, all.count)
            }
            return (index + 1, all.count)
        }
        guard let current = lastResult,
              let index = highlightedResultIndices[linearPosition(of: current)] else {
            return (0, highlightedResults.count)
        }
        return (index + 1, highlightedResults.count)
    }

    /// Rebuilds the independent render highlights without touching user selection.
    @discardableResult
    func updateHighlights(term: String, options: SearchOptions, selectFirst: Bool) -> (index: Int, total: Int) {
        highlightedResults = findAll(term: term, options: options)
        rebuildHighlightIndex()
        highlightedTerm = term
        highlightedOptions = options
        if selectFirst {
            lastResult = highlightedResults.first
            lastSelection = lastResult.map { selection(for: $0) }
        } else if lastResult == nil
                    || !highlightedResults.contains(where: { $0.row == lastResult?.row && $0.col == lastResult?.col }) {
            lastResult = highlightedResults.first
            lastSelection = lastResult.map { selection(for: $0) }
        }
        guard let current = lastResult,
              let index = highlightedResultIndices[linearPosition(of: current)] else {
            return (0, highlightedResults.count)
        }
        return (index + 1, highlightedResults.count)
    }

    func highlightKind(row: Int, column: Int, width: Int) -> HighlightKind? {
        let cols = max(terminal.cols, 1)
        let cellStart = row * cols + column
        let cellEnd = cellStart + max(width, 1)
        for result in highlightedResultsByRow[row] ?? [] {
            let resultStart = linearPosition(of: result)
            let resultEnd = resultStart + max(result.size, 1)
            if cellStart < resultEnd && cellEnd > resultStart {
                if let current = lastResult, current.row == result.row && current.col == result.col {
                    return .current
                }
                return .match
            }
        }
        return nil
    }

    private func rebuildHighlightIndex() {
        highlightedResultsByRow = [:]
        highlightedResultIndices = [:]
        let cols = max(terminal.cols, 1)
        for (index, result) in highlightedResults.enumerated() {
            let start = linearPosition(of: result)
            let end = start + max(result.size, 1) - 1
            highlightedResultIndices[start] = index
            for row in (start / cols)...(end / cols) {
                highlightedResultsByRow[row, default: []].append(result)
            }
        }
    }

    private func linearPosition(of result: SearchResult) -> Int {
        result.row * max(terminal.cols, 1) + result.col
    }

}
