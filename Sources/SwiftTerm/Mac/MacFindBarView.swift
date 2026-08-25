//
//  MacFindBarView.swift
//  SwiftTerm
//

#if os(macOS)
import AppKit

final class TerminalFindBarView: NSVisualEffectView, NSSearchFieldDelegate {
    static let statusFont = NSFont.monospacedDigitSystemFont(
        ofSize: NSFont.smallSystemFontSize, weight: .regular)
    static let statusWidth = ceil(max(
        ("999 of 999" as NSString).size(withAttributes: [.font: statusFont]).width,
        ("No matches" as NSString).size(withAttributes: [.font: statusFont]).width
    ))
    var onSearchChanged: ((String) -> Void)?
    var onFindNext: (() -> Void)?
    var onFindPrevious: (() -> Void)?
    var onClose: (() -> Void)?
    var onOptionsChanged: ((SearchOptions) -> Void)?

    private let searchField = NSSearchField()
    private let previousButton = FindBarButton()
    private let nextButton = FindBarButton()
    private let closeButton = FindBarButton()
    private let statusLabel = NSTextField(labelWithString: "")
    private let caseSensitiveButton = NSButton(checkboxWithTitle: "Aa", target: nil, action: nil)
    private let regexButton = NSButton(checkboxWithTitle: ".*", target: nil, action: nil)
    private let wholeWordButton = NSButton(checkboxWithTitle: "Word", target: nil, action: nil)

    var searchText: String {
        get { searchField.stringValue }
        set { searchField.stringValue = newValue }
    }

    var options: SearchOptions {
        SearchOptions(
            caseSensitive: searchText.rangeOfCharacter(from: .uppercaseLetters) != nil,
            regex: false,
            wholeWord: false
        )
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    func focus() {
        window?.makeFirstResponder(searchField)
    }

    func updateMatchStatus(index: Int, total: Int) {
        statusLabel.stringValue = total == 0 ? "No matches" : "\(index) of \(total)"
        previousButton.isEnabled = total > 0
        nextButton.isEnabled = total > 0
    }

    private func setup() {
        wantsLayer = true
        material = .popover
        blendingMode = .withinWindow
        state = .active
        layer?.cornerRadius = 8
        layer?.masksToBounds = true

        searchField.placeholderString = "Find"
        searchField.delegate = self
        searchField.translatesAutoresizingMaskIntoConstraints = false
        searchField.sendsSearchStringImmediately = true
        searchField.target = self
        searchField.action = #selector(searchFieldAction)
        searchField.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        searchField.setContentHuggingPriority(.defaultLow, for: .horizontal)

        configureButton(previousButton, symbol: "chevron.up", tooltip: "Previous")
        previousButton.target = self
        previousButton.action = #selector(previousTapped)

        configureButton(nextButton, symbol: "chevron.down", tooltip: "Next")
        nextButton.target = self
        nextButton.action = #selector(nextTapped)

        configureButton(closeButton, symbol: "xmark", tooltip: "Close")
        closeButton.target = self
        closeButton.action = #selector(closeTapped)

        // Keep keyboard navigation deterministic even when macOS Full Keyboard
        // Access is disabled. AppKit may recalculate a containing window's key
        // loop, so each button handles Tab directly as well as exposing links.
        let controls = [searchField, previousButton, nextButton, closeButton] as [NSControl]
        for control in controls { control.refusesFirstResponder = false }
        for (control, next) in zip(
            controls, controls.dropFirst() + controls.prefix(1))
        {
            control.nextKeyView = next
        }
        previousButton.onTab = { [weak self] backward in
            self?.moveFocus(from: self?.previousButton, backward: backward)
        }
        nextButton.onTab = { [weak self] backward in
            self?.moveFocus(from: self?.nextButton, backward: backward)
        }
        closeButton.onTab = { [weak self] backward in
            self?.moveFocus(from: self?.closeButton, backward: backward)
        }

        statusLabel.textColor = .secondaryLabelColor
        statusLabel.font = Self.statusFont
        statusLabel.alignment = .right
        statusLabel.setContentHuggingPriority(.required, for: .horizontal)

        configureOptionButton(caseSensitiveButton, tooltip: "Case Sensitive")
        configureOptionButton(regexButton, tooltip: "Regex")
        configureOptionButton(wholeWordButton, tooltip: "Whole Word")

        let stack = NSStackView(views: [
            searchField,
            previousButton,
            nextButton,
            statusLabel,
            closeButton
        ])
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false

        addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 6),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -6),
            searchField.widthAnchor.constraint(greaterThanOrEqualToConstant: 200),
            // A changing count must not resize the bar or move its search field.
            statusLabel.widthAnchor.constraint(equalToConstant: Self.statusWidth)
        ])
    }

    var keyboardControls: [NSControl] {
        [searchField, previousButton, nextButton, closeButton]
    }

    static func handlesTab(modifiers: NSEvent.ModifierFlags) -> Bool {
        let modifiers = modifiers.intersection(.deviceIndependentFlagsMask)
        return modifiers.intersection([.command, .control, .option]).isEmpty
    }

    private func moveFocus(from control: NSControl?, backward: Bool) {
        guard let control, let window else { return }
        let controls = keyboardControls
        guard let index = controls.firstIndex(where: { $0 === control }) else { return }
        for distance in 1...controls.count {
            let offset = backward ? -distance : distance
            let candidate = controls[(index + offset + controls.count) % controls.count]
            if candidate.isEnabled && !candidate.isHiddenOrHasHiddenAncestor {
                window.makeFirstResponder(candidate)
                return
            }
        }
    }

    private func configureButton(_ button: NSButton, symbol: String, tooltip: String) {
        button.translatesAutoresizingMaskIntoConstraints = false
        button.bezelStyle = .texturedRounded
        button.setButtonType(.momentaryPushIn)
        button.controlSize = .small
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: tooltip)
        button.toolTip = tooltip
    }

    private func configureOptionButton(_ button: NSButton, tooltip: String) {
        button.setButtonType(.switch)
        button.controlSize = .small
        button.font = NSFont.systemFont(ofSize: 11)
        button.toolTip = tooltip
        button.target = self
        button.action = #selector(optionChanged)
    }

    @objc private func searchFieldAction() {
        if let event = NSApp.currentEvent, event.modifierFlags.contains(.shift) {
            onFindPrevious?()
        } else {
            onFindNext?()
        }
    }

    @objc private func previousTapped() {
        onFindPrevious?()
    }

    @objc private func nextTapped() {
        onFindNext?()
    }

    @objc private func closeTapped() {
        onClose?()
    }

    @objc private func optionChanged() {
        onOptionsChanged?(options)
    }

    func controlTextDidChange(_ obj: Notification) {
        onSearchChanged?(searchField.stringValue)
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if commandSelector == #selector(NSResponder.insertTab(_:)) {
            guard Self.handlesTab(modifiers: NSApp.currentEvent?.modifierFlags ?? []) else {
                return false
            }
            moveFocus(from: searchField, backward: false)
            return true
        }
        if commandSelector == #selector(NSResponder.insertBacktab(_:)) {
            guard Self.handlesTab(modifiers: NSApp.currentEvent?.modifierFlags ?? []) else {
                return false
            }
            moveFocus(from: searchField, backward: true)
            return true
        }
        if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
            onClose?()
            return true
        }
        if commandSelector == #selector(NSResponder.insertNewline(_:)) {
            if NSApp.currentEvent?.modifierFlags.contains(.shift) == true {
                onFindPrevious?()
            } else {
                onFindNext?()
            }
            return true
        }
        if commandSelector == #selector(NSResponder.moveDown(_:)) {
            onFindNext?()
            return true
        }
        if commandSelector == #selector(NSResponder.insertNewlineIgnoringFieldEditor(_:))
            || commandSelector == #selector(NSResponder.moveUp(_:)) {
            onFindPrevious?()
            return true
        }
        return false
    }
}

private final class FindBarButton: NSButton {
    var onTab: ((Bool) -> Void)?

    override func keyDown(with event: NSEvent) {
        let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if event.keyCode == 48 && TerminalFindBarView.handlesTab(modifiers: modifiers) {
            onTab?(modifiers.contains(.shift))
            return
        }
        super.keyDown(with: event)
    }
}
#endif
