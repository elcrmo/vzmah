import Foundation

/// A button on the panel above the keys.
public struct QuickButton: Codable, Equatable {
    public enum Action: String, Codable, CaseIterable {
        case copy, cut, paste, cursorStart, cursorEnd, emoji, hideKeyboard, settings
        /// Made by the user: inserts `text`.
        case text
    }

    public var action: Action
    /// Icon name and inserted text, for the user's own buttons only.
    public var icon: String
    public var text: String
    public var isHidden = false

    public init(_ action: Action, icon: String = "", text: String = "") {
        self.action = action
        self.icon = icon
        self.text = text
    }

    /// The saved buttons in the user's order, plus built-in ones that were added since.
    public static func merged(_ saved: [QuickButton]) -> [QuickButton] {
        saved + Action.allCases.filter { action in
            action != .text && !saved.contains { $0.action == action }
        }.map { QuickButton($0) }
    }

    /// What a new button would insert: the selection, or else the line with the cursor.
    public static func draftText(in target: TextTarget) -> String {
        let selected = target.selectedText
        let line = String(target.textBeforeCursor.reversed().prefix { !$0.isNewline }.reversed())
            + target.textAfterCursor.prefix { !$0.isNewline }
        return (selected.isEmpty ? line : selected).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
