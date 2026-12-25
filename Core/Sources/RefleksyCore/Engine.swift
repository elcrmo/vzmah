import Foundation

/// The text field being edited. UITextDocumentProxy on the phone, a string in tests.
public protocol TextTarget: AnyObject {
    var textBeforeCursor: String { get }
    var textAfterCursor: String { get }
    var selectedText: String { get }
    func insert(_ text: String)
    func deleteBackward()
    /// Positive moves forward.
    func moveCursor(by characters: Int)
}

extension TextTarget {
    var hasSelection: Bool { !selectedText.isEmpty }
}

public enum ShiftState: Equatable { case off, on, locked }

public enum AutoCapitalization: Equatable { case none, words, sentences, all }

/// All typing behaviour: turns taps and swipes into edits of the text.
public final class Engine {
    public struct Bar: Equatable {
        public var items: [String] = []
        public var selected = 0

        public init(items: [String] = [], selected: Int = 0) {
            self.items = items
            self.selected = selected
        }
    }

    // What the last space or suggestion left behind, so that swipes can revise it.
    private struct Committed {
        var typed: [Tap]
        var options: [String]
        var selected: Int
        /// Text after the word that belongs to the commit: " " or nothing.
        var trailing: String
        /// The text before the word, to know the place again later.
        var place = ""
        var word: String { options[selected] }
    }

    private enum State {
        case idle
        case composing([Tap])
        case committed(Committed)
        case punctuation(Int)
    }

    static let punctuation = [".", ",", "?", "!", ":", ";", "…", " —"]
    private static let attached: Set<Character> = [".", ",", "?", "!", ":", ";", "…", ")", "]", "}", "»"]
    private static let closing: Set<Character> = [")", "]", "}", "»"]
    private static let sentenceEnds: Set<Character> = [".", "!", "?", "…"]

    public private(set) var language: Language
    public private(set) var shift: ShiftState = .off
    public private(set) var bar = Bar()
    public var autocorrects = true
    public var capitalization: AutoCapitalization = .sentences
    /// Set for a moment when a swipe up teaches or forgets a word.
    public private(set) var notice: String?

    private let target: TextTarget
    private var correctors: [Language: Corrector] = [:]
    public let personal: [Language: PersonalWords]
    private var state: State = .idle
    /// The latest commits, so that erasing back to a word brings its choices back.
    private var history: [Committed] = []
    /// Words the user chose over a correction. Not corrected again this session.
    private var accepted: Set<String> = []
    /// Text that `shift` was last worked out from.
    private var seenText: String?

    public init(target: TextTarget, language: Language, personal: [Language: PersonalWords]) {
        self.target = target
        self.language = language
        self.personal = personal
        updateShift()
    }

    public func install(_ lexicon: Lexicon) {
        correctors[lexicon.language] = Corrector(lexicon: lexicon)
        refreshBar()
    }

    // MARK: Input

    public func type(_ character: Character, at point: KeyPoint? = nil) {
        notice = nil
        let isLetter = language.owns(character) || (character == "'" && isComposing)
        guard isLetter else { return typeSymbol(character) }
        let shown = shift == .off ? character : Character(character.uppercased())
        var taps: [Tap] = []
        if case .composing(let existing) = state, !target.hasSelection { taps = existing }
        if taps.isEmpty, !target.hasSelection {
            // The cursor may be at the end of a word typed earlier.
            taps = trailingWord(of: target.textBeforeCursor).map { Tap($0) }
        }
        target.insert(String(shown))
        taps.append(Tap(shown, at: point))
        state = .composing(taps)
        finish()
    }

    private func typeSymbol(_ character: Character) {
        if case .composing(let taps) = state { commit(taps, trailing: "") }
        let text = target.textBeforeCursor
        // The space that came with a word or an earlier mark moves behind this one: "да? )" becomes "да?) ".
        let followsMark = text.dropLast().last.map(Self.attached.contains) ?? false
        if Self.attached.contains(character), !target.hasSelection, text.hasSuffix(" "), hasAutomaticSpace || followsMark {
            target.deleteBackward()
            target.insert("\(character) ")
        } else {
            target.insert(String(character))
        }
        state = .idle
        finish()
    }

    /// Inserts ready text as it is: from the clipboard or a button of the user's own.
    public func insert(_ text: String) {
        notice = nil
        target.insert(text)
        state = .idle
        finish()
    }

    /// Swipe right, or a tap on the space bar.
    public func space() {
        notice = nil
        if case .composing(let taps) = state, !target.hasSelection {
            commit(taps, trailing: " ")
            finish()
            return
        }
        let text = target.textBeforeCursor
        if !target.hasSelection, autocorrects, text.hasSuffix(" "),
           let last = text.dropLast().last, last.isLetter || last.isNumber || last == ")" {
            target.deleteBackward()
            target.insert(Self.punctuation[0] + " ")
            state = .punctuation(0)
        } else {
            target.insert(" ")
            state = .idle
        }
        finish()
    }

    public func enter() {
        notice = nil
        if case .composing(let taps) = state, !target.hasSelection { commit(taps, trailing: "") }
        target.insert("\n")
        state = .idle
        finish()
    }

    public func backspace() {
        notice = nil
        if target.hasSelection {
            target.deleteBackward()
            state = .idle
            return finish()
        }
        let remaining = target.textBeforeCursor.dropLast()
        target.deleteBackward()
        if case .composing(let taps) = state, taps.count > 1 {
            state = .composing(Array(taps.dropLast()))
        } else {
            let word = trailingWord(of: String(remaining))
            state = word.isEmpty ? recalled(in: String(remaining)) : .composing(word.map { Tap($0) })
        }
        finish(before: String(remaining))
    }

    /// Swipe left: removes the last word, or the punctuation after it.
    public func deleteWord() {
        notice = nil
        if target.hasSelection { return backspace() }
        let text = target.textBeforeCursor
        var count = 0
        var rest = Substring(text)
        func drop(while matches: (Character) -> Bool) {
            while let last = rest.last, matches(last) { rest.removeLast(); count += 1 }
        }
        if case .punctuation(let index) = state, text.hasSuffix(Self.punctuation[index] + " ") {
            for _ in 0 ..< Self.punctuation[index].count + 1 { target.deleteBackward() }
            target.insert(" ")
            state = .idle
            return finish()
        }
        drop { $0 == " " }
        if let last = rest.last, last.isNewline {
            if count == 0 { rest.removeLast(); count = 1 }
        } else if let last = rest.last, Self.isWordCharacter(last) || last.isNumber {
            drop { Self.isWordCharacter($0) || $0.isNumber }
        } else {
            drop { !$0.isWhitespace && !Self.isWordCharacter($0) && !$0.isNumber }
        }
        for _ in 0 ..< max(count, 1) { target.deleteBackward() }
        state = recalled(in: String(rest))
        finish(before: String(rest))
    }

    /// Swipe down.
    public func nextOption() { step(1) }

    /// Swipe up. On the typed word itself it teaches or forgets that word.
    public func previousOption() { step(-1) }

    /// A tap on the suggestion bar.
    public func choose(_ index: Int) {
        notice = nil
        guard bar.items.indices.contains(index) else { return }
        if case .composing(let taps) = state { commit(taps, trailing: " ") }
        select(index)
        finish()
    }

    /// Call after changing `autocorrects` or `capitalization`.
    public func optionsChanged() { finish() }

    public func toggleShift() {
        shift = shift == .off ? .on : .off
    }

    public func lockShift() { shift = .locked }

    public func use(_ language: Language) {
        if case .composing = state { state = .idle }
        self.language = language
        refreshBar()
    }

    /// The field changed for a reason other than this engine: the cursor moved, the
    /// app cleared the text and so on.
    public func contextChanged() {
        let text = target.textBeforeCursor
        switch state {
        case .idle:
            if text == seenText { return }
        case .composing(let taps):
            let typed = String(taps.map(\.character))
            let word = trailingWord(of: text)
            // Fields can report a moment late, so a prefix of the word is fine.
            if text.hasSuffix(typed) || (!word.isEmpty && typed.hasPrefix(word)) { return }
            state = .idle
        case .committed(let commit):
            if text.hasSuffix(commit.word + commit.trailing) { return }
            state = .idle
        case .punctuation(let index):
            if text.hasSuffix(Self.punctuation[index] + " ") { return }
            state = .idle
        }
        finish()
    }

    // MARK: Cursor

    public func moveCursor(by characters: Int) {
        notice = nil
        let limit = characters < 0 ? target.textBeforeCursor.count : target.textAfterCursor.count
        // The field shows only some of its text, so an empty side may still have a line break to cross.
        let steps = max(min(abs(characters), limit), 1)
        target.moveCursor(by: characters < 0 ? -steps : steps)
        state = .idle
        finish()
    }

    /// Fields do not tell where lines wrap, so long lines are taken as `columns` wide.
    public func moveCursorVertically(down: Bool, columns: Int = 34) {
        moveCursor(by: down ? Self.offsetDown(target.textBeforeCursor, target.textAfterCursor, columns)
                            : -Self.offsetUp(target.textBeforeCursor, columns))
    }

    private static func offsetUp(_ before: String, _ columns: Int) -> Int {
        let lines = before.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        let column = lines[lines.count - 1].count
        if column >= columns || lines.count < 2 { return columns }
        let previous = lines[lines.count - 2].count
        // The last visual row of the line above.
        let lastRow = previous % columns
        return column + 1 + max(lastRow - column, 0)
    }

    private static func offsetDown(_ before: String, _ after: String, _ columns: Int) -> Int {
        let column = (before.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).last?.count ?? 0) % columns
        let lines = after.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        let rest = lines[0].count
        if column + rest >= columns || lines.count < 2 { return columns }
        return rest + 1 + min(column, lines[1].count)
    }

    // MARK: Editing

    private var isComposing: Bool { if case .composing = state { return true } else { return false } }

    private var hasAutomaticSpace: Bool {
        if case .committed(let commit) = state { return commit.trailing == " " }
        return false
    }

    private func commit(_ taps: [Tap], trailing: String) {
        let typed = String(taps.map(\.character))
        let (options, chosen) = options(for: taps)
        let place = Self.place(of: typed, in: target.textBeforeCursor)
        if options[chosen] != typed { replace(typed, with: options[chosen] + trailing) }
        else if !trailing.isEmpty { target.insert(trailing) }
        personal[language]?.noteUse(options[chosen])
        let commit = Committed(typed: taps, options: options, selected: chosen, trailing: trailing, place: place)
        state = .committed(commit)
        history = history.suffix(30) + [commit]
    }

    private static func place(of word: String, in text: String) -> String {
        String(text.dropLast(word.count).suffix(20))
    }

    /// The commit that wrote the word at the end of `text`, if it is still known.
    private func recall(in text: String) -> Committed? {
        let trailing = text.hasSuffix(" ") ? " " : ""
        let body = String(text.dropLast(trailing.count))
        guard var commit = history.last(where: { commit in
            guard body.hasSuffix(commit.word) else { return false }
            // Fields may cut off the start of their text.
            let place = Self.place(of: commit.word, in: body)
            return place.hasSuffix(commit.place) && !(commit.place.isEmpty && place.last.map(Self.isWordCharacter) == true)
                || !place.isEmpty && commit.place.hasSuffix(place)
        }) else { return nil }
        commit.trailing = trailing
        return commit
    }

    /// The word before a space can be revised again; without the space it is being typed.
    private func recalled(in text: String) -> State {
        text.hasSuffix(" ") ? recall(in: text).map(State.committed) ?? .idle : .idle
    }

    /// The typed word first, then dictionary words, and which one autocorrect picks.
    private func options(for taps: [Tap]) -> ([String], Int) {
        let typed = String(taps.map(\.character))
        guard autocorrects, let corrector = correctors[language] else { return ([typed], 0) }
        let result = corrector.correct(taps, personal: personal[language]?.words ?? [:])
        var options = [typed]
        for candidate in result.candidates {
            let word = matchCase(of: typed, candidate.word)
            if !options.contains(word) { options.append(word) }
        }
        guard let replacement = result.replacement, !accepted.contains(typed.lowercased()) else {
            // "i" is a word, but it is always written as a capital.
            if language == .english, typed == "i" { return (["i", "I"], 1) }
            return (options, 0)
        }
        return (options, options.firstIndex(of: matchCase(of: typed, replacement)) ?? 0)
    }

    private func matchCase(of typed: String, _ word: String) -> String {
        let letters = typed.filter(\.isLetter)
        if letters.count > 1, letters.allSatisfy(\.isUppercase) { return word.uppercased() }
        let isPronoun = language == .english && (word == "i" || word.hasPrefix("i'"))
        if letters.first?.isUppercase == true || isPronoun {
            return word.prefix(1).uppercased() + word.dropFirst()
        }
        return word
    }

    private func step(_ direction: Int) {
        notice = nil
        if target.hasSelection { return }
        switch state {
        case .composing(let taps):
            if var old = recall(in: target.textBeforeCursor), old.word == String(taps.map(\.character)) {
                target.insert(" ")
                old.trailing = " "
                state = .committed(old)
            } else {
                commit(taps, trailing: " ")
            }
        case .idle: reopenLastWord()
        case .committed, .punctuation: break
        }
        switch state {
        case .committed(let commit):
            let next = commit.selected + direction
            if next < 0 { toggleLearned(commit.word) } else { select(next) }
        case .punctuation(let index):
            let count = Self.punctuation.count
            select((index + direction + count) % count)
        case .idle, .composing: break
        }
        finish()
    }

    private func toggleLearned(_ word: String) {
        guard let words = personal[language] else { return }
        if words.contains(word) {
            words.forget(word)
            notice = "− \(word)"
        } else {
            words.learn(word)
            notice = "+ \(word)"
        }
    }

    private func select(_ index: Int) {
        switch state {
        case .committed(var commit):
            guard commit.options.indices.contains(index), index != commit.selected else { return }
            let old = commit.word + commit.trailing
            guard target.textBeforeCursor.hasSuffix(old) else { state = .idle; return }
            commit.selected = index
            replace(old, with: commit.word + commit.trailing)
            accepted.insert(commit.word.lowercased())
            history = history.suffix(30) + [commit]
            state = .committed(commit)
        case .punctuation(let current):
            guard Self.punctuation.indices.contains(index), index != current else { return }
            let old = Self.punctuation[current] + " "
            guard target.textBeforeCursor.hasSuffix(old) else { state = .idle; return }
            replace(old, with: Self.punctuation[index] + " ")
            state = .punctuation(index)
        case .idle, .composing: break
        }
    }

    /// Makes the word before the cursor revisable again.
    private func reopenLastWord() {
        let text = target.textBeforeCursor
        if let old = recall(in: text) { return state = .committed(old) }
        let trailing = text.hasSuffix(" ") ? " " : ""
        let word = trailingWord(of: String(text.dropLast(trailing.count)))
        guard !word.isEmpty else { return }
        let taps = word.map { Tap($0) }
        state = .committed(Committed(typed: taps, options: options(for: taps).0, selected: 0, trailing: trailing))
    }

    /// Replaces `old` right before the cursor, touching only what differs.
    private func replace(_ old: String, with new: String) {
        let common = zip(old, new).prefix { $0 == $1 }.count
        for _ in 0 ..< old.count - common { target.deleteBackward() }
        if new.count > common { target.insert(String(new.dropFirst(common))) }
    }

    // MARK: After an edit

    private func finish(before text: String? = nil) {
        updateShift(before: text)
        refreshBar()
    }

    private func updateShift(before text: String? = nil) {
        let text = text ?? target.textBeforeCursor
        seenText = text
        if shift == .locked { return }
        let trimmed = text.reversed().drop { $0 == " " }
        // "Да?) " ends a sentence too.
        let sentence = trimmed.drop(while: Self.closing.contains)
        switch capitalization {
        case .none: shift = .off
        case .all: shift = .on
        case .words: shift = text.last.map { $0.isWhitespace } ?? true ? .on : .off
        case .sentences:
            if let last = trimmed.first {
                let ended = sentence.first.map(Self.sentenceEnds.contains) == true && text.last == " "
                shift = ended || last.isNewline ? .on : .off
            } else {
                shift = .on
            }
        }
    }

    private func refreshBar() {
        switch state {
        case .idle: bar = Bar()
        case .composing(let taps):
            let (options, chosen) = options(for: taps)
            bar = Bar(items: options, selected: chosen)
        case .committed(let commit): bar = Bar(items: commit.options, selected: commit.selected)
        case .punctuation(let index): bar = Bar(items: Self.punctuation, selected: index)
        }
    }

    private static func isWordCharacter(_ c: Character) -> Bool { c.isLetter || c == "'" || c == "-" }

    /// The word right before the cursor, if it is written in the current language.
    private func trailingWord(of text: String) -> String {
        let word = String(text.reversed().prefix(while: Self.isWordCharacter).reversed())
        let letters = word.lowercased().filter(\.isLetter)
        return !letters.isEmpty && letters.allSatisfy(language.owns) ? word : ""
    }
}
