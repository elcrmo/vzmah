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
        /// Letters typed since these choices were made. They fade with each one.
        public var age = 0

        public init(items: [String] = [], selected: Int = 0, age: Int = 0) {
            self.items = items
            self.selected = selected
            self.age = age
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
        /// Written without lifting the finger. The space after it comes with whatever is next.
        var isGlided = false
        var word: String { options[selected] }
    }

    private enum State {
        case idle
        case composing([Tap])
        case committed(Committed)
        /// Which mark, and the text after it that belongs to it: " " or nothing.
        case punctuation(Int, trailing: String)
    }

    static let punctuation = [".", ",", "?", "!", ":", ";", "…", " —"]
    private static let attached: Set<Character> = [".", ",", "?", "!", ":", ";", "…", ")", "]", "}", "»"]
    private static let opening: Set<Character> = ["(", "[", "{", "«"]
    private static let closing: Set<Character> = [")", "]", "}", "»"]
    private static let sentenceEnds: Set<Character> = [".", "!", "?", "…"]

    public private(set) var language: Language
    public private(set) var shift: ShiftState = .off
    public private(set) var bar = Bar()
    public var autocorrects = true
    public var capitalization: AutoCapitalization = .sentences
    /// Whether to work out the words likely to come next.
    public var predicts = false
    /// Words likely to come next, shown after a space. Empty otherwise.
    public private(set) var predictions: [String] = []
    /// Set for a moment when a swipe up teaches or forgets a word.
    public private(set) var notice: String?

    /// Works out corrections on another thread while a word is typed, so that the space is instant.
    public var preparesCorrections = false
    private var prepared: (taps: [Tap], language: Language, result: Corrector.Result)?
    private var preparation: DispatchWorkItem?

    private let target: TextTarget
    private var correctors: [Language: Corrector] = [:]
    private var decoders: [Language: GlideDecoder] = [:]
    private var nextWords: [Language: NextWords] = [:]
    public let personal: [Language: PersonalWords]
    private var state: State = .idle
    /// The latest commits, so that erasing back to a word brings its choices back.
    private var history: [Committed] = []
    /// The word or mark before the letters being typed: swipes still revise it.
    private var previous: State = .idle
    /// Letters typed since `previous` was last revised.
    private var previousAge = 0
    /// Words the user chose over a correction. Not corrected again this session.
    private var accepted: Set<String> = []
    /// Names the user wants in lower case this session.
    private var uncapitalized: Set<String> = []
    /// Text that `shift` was last worked out from.
    private var seenText: String?

    public init(target: TextTarget, language: Language, personal: [Language: PersonalWords]) {
        self.target = target
        self.language = language
        self.personal = personal
        updateShift()
    }

    public func install(_ next: NextWords) {
        nextWords[next.language] = next
    }

    /// Clears the pairs learned from the user's typing.
    public func forgetPairs() { nextWords.values.forEach { $0.removeAll() } }

    public func install(_ lexicon: Lexicon) {
        correctors[lexicon.language] = Corrector(lexicon: lexicon)
        decoders[lexicon.language] = GlideDecoder(lexicon: lexicon)
        refreshBar()
    }

    // MARK: Input

    public func type(_ character: Character, at point: KeyPoint? = nil) {
        notice = nil
        let isLetter = language.owns(character) || (character == "'" && isComposing)
        if isLetter || character.isNumber || character.isLetter || Self.opening.contains(character) { leaveGlidedWord() }
        guard isLetter else { return typeSymbol(character) }
        let shown = shift == .off ? character : Character(character.uppercased())
        var taps: [Tap] = []
        if case .composing(let existing) = state, !target.hasSelection {
            taps = existing
            previousAge += 1
        } else {
            previous = target.hasSelection ? .idle : state
            previousAge = 1
        }
        if taps.isEmpty, !target.hasSelection {
            // The cursor may be at the end of a word typed earlier.
            taps = trailingWord(of: target.textBeforeCursor).map { Tap($0) }
        }
        target.insert(String(shown))
        taps.append(Tap(shown, at: point))
        state = .composing(taps)
        finish()
        if preparesCorrections { prepareCorrection(of: taps) }
    }

    /// A word drawn over the letters without lifting the finger.
    public func glide(along way: [KeyPoint]) {
        notice = nil
        guard let decoder = decoders[language] else { return }
        let found = decoder.words(along: way, personal: personal[language]?.words ?? [:])
        guard !found.isEmpty else { return }
        if !target.hasSelection {
            if case .composing(let taps) = state { commit(taps, trailing: " ") } else { leaveGlidedWord() }
            if let last = target.textBeforeCursor.last, last.isLetter || last.isNumber || last == "—" || Self.attached.contains(last) {
                target.insert(" ")
            }
        }
        if shift == .off { updateShift() }
        var options: [String] = []
        for word in found {
            let lower = matchCase(of: "", word), upper = lower.prefix(1).uppercased() + lower.dropFirst()
            let shown = shift == .locked ? word.uppercased() : shift == .on ? upper : lower
            if !options.contains(shown) { options.append(shown) }
        }
        let place = String(target.textBeforeCursor.suffix(20))
        target.insert(options[0])
        personal[language]?.noteUse(options[0])
        notePair(before: place, options[0])
        let commit = Committed(typed: options[0].map { Tap($0) }, options: options, selected: 0, trailing: "",
                               place: place, isGlided: true)
        state = .committed(commit)
        history = history.suffix(30) + [commit]
        finish()
    }

    /// Puts in a word that was offered as the next one.
    public func predict(_ index: Int) {
        guard predictions.indices.contains(index), !target.hasSelection else { return }
        notice = nil
        if case .composing(let taps) = state { commit(taps, trailing: " ") } else { leaveGlidedWord() }
        let text = target.textBeforeCursor
        if let last = text.last, !last.isWhitespace, !Self.opening.contains(last) { target.insert(" ") }
        let place = String(target.textBeforeCursor.suffix(20))
        var options = predictions
        options.swapAt(0, index)
        target.insert(options[0] + " ")
        personal[language]?.noteUse(options[0])
        notePair(before: place, options[0])
        let commit = Committed(typed: options[0].map { Tap($0) }, options: options, selected: 0, trailing: " ", place: place)
        state = .committed(commit)
        history = history.suffix(30) + [commit]
        finish()
    }

    /// Remembers which word came after which, so that it can be offered next time.
    private func notePair(before place: String, _ word: String) {
        guard let next = nextWords[language], place.hasSuffix(" ") else { return }
        let earlier = trailingWord(of: String(place.dropLast()))
        // Only whole words: the start of the field may be cut off.
        guard !earlier.isEmpty, earlier.count < place.count - 1 || place.count < 20 else { return }
        next.note(earlier, then: word)
    }

    private func updatePredictions() {
        predictions = []
        guard predicts, !target.hasSelection, let next = nextWords[language] else { return }
        let text = target.textBeforeCursor
        let word: String
        switch state {
        case .committed(let commit) where text.hasSuffix(commit.word + commit.trailing):
            word = commit.word
        case .idle where text.hasSuffix(" "):
            word = trailingWord(of: String(text.dropLast()))
        default: return
        }
        guard !word.isEmpty else { return }
        predictions = next.after(word).map { found in
            let shown = matchCase(of: "", found)
            return shift == .locked ? shown.uppercased() : shift == .on ? shown.prefix(1).uppercased() + shown.dropFirst() : shown
        }
    }

    /// Writes the space that a drawn word is still waiting for. False if there is none to write.
    @discardableResult
    private func leaveGlidedWord() -> Bool {
        guard case .committed(var commit) = state, commit.isGlided, commit.trailing.isEmpty, !target.hasSelection,
              target.textBeforeCursor.hasSuffix(commit.word) else { return false }
        target.insert(" ")
        commit.trailing = " "
        state = .committed(commit)
        if shift != .on { updateShift() }
        return true
    }

    private func prepareCorrection(of taps: [Tap]) {
        preparation?.cancel()
        guard autocorrects, let corrector = correctors[language] else { return }
        let words = personal[language]?.words ?? [:], language = language
        let work = DispatchWorkItem { [weak self] in
            let result = corrector.correct(taps, personal: words)
            DispatchQueue.main.async { self?.prepared = (taps, language, result) }
        }
        preparation = work
        Self.queue.async(execute: work)
    }

    private static let queue = DispatchQueue(label: "corrections", qos: .userInitiated)

    private func correction(of taps: [Tap], by corrector: Corrector) -> Corrector.Result {
        if let prepared, prepared.taps == taps, prepared.language == language { return prepared.result }
        return corrector.correct(taps, personal: personal[language]?.words ?? [:])
    }

    private func typeSymbol(_ character: Character) {
        if case .composing(let taps) = state { commit(taps, trailing: "") }
        let text = target.textBeforeCursor
        // The space that came with a word or an earlier mark moves behind this one: "да? )" becomes "да?) ".
        let followsMark = text.dropLast().last.map(Self.attached.contains) ?? false
        if Self.attached.contains(character), !target.hasSelection, text.hasSuffix(" "), hasAutomaticSpace || followsMark {
            target.deleteBackward()
            target.insert("\(character) ")
            state = mark(at: target.textBeforeCursor)
        } else {
            target.insert(String(character))
            state = .idle
        }
        finish()
    }

    /// Inserts ready text as it is: from the clipboard or a button of the user's own.
    public func insert(_ text: String) {
        notice = nil
        if text.first.map({ $0.isLetter || $0.isNumber }) == true { leaveGlidedWord() }
        target.insert(text)
        state = .idle
        finish()
    }

    /// Swipe right, or a tap on the space bar.
    public func space() {
        notice = nil
        if leaveGlidedWord() { return finish() }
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
            state = .punctuation(0, trailing: " ")
        } else if !target.hasSelection, text.hasSuffix(" "), case .punctuation(let index, _) = lastMark(in: text) {
            // Each further swipe adds the same mark: "да. " becomes "да.. ".
            target.deleteBackward()
            target.insert(Self.punctuation[index].trimmingCharacters(in: .whitespaces) + " ")
            state = .punctuation(index, trailing: " ")
        } else {
            target.insert(" ")
            state = text.hasSuffix(" ") ? .idle : mark(at: text + " ")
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
        // A drawn word goes the way it came: at once.
        if case .committed(let commit) = state, commit.isGlided, commit.trailing.isEmpty { return deleteWord() }
        let remaining = target.textBeforeCursor.dropLast()
        target.deleteBackward()
        if case .composing(let taps) = state, taps.count > 1 {
            state = .composing(Array(taps.dropLast()))
            previousAge = max(previousAge - 1, 0)
        } else {
            let word = trailingWord(of: String(remaining))
            state = word.isEmpty ? recalled(in: String(remaining)) : .composing(word.map { Tap($0) })
            previous = .idle
        }
        finish(before: String(remaining))
    }

    /// Swipe left: removes the last word, or the punctuation after it.
    public func deleteWord() {
        notice = nil
        if target.hasSelection { return backspace() }
        let text = target.textBeforeCursor
        var count = 0
        var rest = text, kept = ""
        func drop(while matches: (Character) -> Bool) {
            while let last = rest.last, matches(last) { rest.removeLast(); count += 1 }
        }
        drop { $0 == " " }
        if let last = rest.last, last.isNewline {
            if count == 0 { rest.removeLast(); count = 1 }
        } else if let last = rest.last, Self.isWordCharacter(last) || last.isNumber {
            drop { Self.isWordCharacter($0) || $0.isNumber }
        } else {
            // Marks go one by one, and the space after them stays: "да?! " becomes "да? ".
            let hasSpace = count > 0
            if rest.popLast() != nil { count += 1 }
            if hasSpace, let last = rest.last, !last.isWhitespace { kept = " " }
        }
        for _ in 0 ..< max(count, 1) { target.deleteBackward() }
        if !kept.isEmpty { target.insert(kept) }
        let left = rest + kept
        state = recalled(in: left)
        if case .idle = state, left.hasSuffix(" ") { state = mark(at: left) }
        finish(before: left)
    }

    /// Swipe down.
    public func nextOption() { step(1) }

    /// Swipe up. On the typed word itself it teaches or forgets that word.
    public func previousOption() { step(-1) }

    /// Takes the message about a learned word away again.
    public func clearNotice() { notice = nil }

    /// Call after changing `autocorrects` or `capitalization`.
    public func optionsChanged() { finish() }

    /// The shift key changes how the next words are offered.
    private func shiftChanged() { updatePredictions() }

    public func toggleShift() {
        shift = shift == .off ? .on : .off
        shiftChanged()
    }

    public func lockShift() {
        shift = .locked
        shiftChanged()
    }

    public func use(_ language: Language) {
        if case .composing = state { state = .idle }
        self.language = language
        refreshBar()
        updatePredictions()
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
        case .punctuation(let index, let trailing):
            if text.hasSuffix(Self.punctuation[index] + trailing) { return }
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
        notePair(before: place, options[chosen])
        preparation?.cancel()
        prepared = nil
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

    /// The mark just written, or else the one at the end of `text`.
    private func lastMark(in text: String) -> State {
        if autocorrects, case .punctuation(let index, let trailing) = state, text.hasSuffix(Self.punctuation[index] + trailing) { return state }
        return mark(at: text)
    }

    /// The mark at the end of `text`, ready to be swapped for another.
    private func mark(at text: String) -> State {
        let trailing = text.hasSuffix(" ") ? " " : ""
        guard autocorrects, let last = text.dropLast(trailing.count).last,
              let index = Self.punctuation.firstIndex(of: String(last)) else { return .idle }
        return .punctuation(index, trailing: trailing)
    }

    /// The typed word first, then dictionary words, and which one autocorrect picks.
    private func options(for taps: [Tap]) -> ([String], Int) {
        let typed = String(taps.map(\.character))
        guard autocorrects, let corrector = correctors[language] else { return ([typed], 0) }
        let result = correction(of: taps, by: corrector)
        var options = [typed]
        for candidate in result.candidates {
            let word = matchCase(of: typed, candidate.word)
            if !options.contains(word) { options.append(word) }
        }
        let lower = typed.lowercased()
        let spelling = corrector.lexicon.spelling(of: lower)
        if spelling != .plain {
            let name = matchCase(of: typed, spelling == .both ? Self.capitalized(lower) : lower)
            if name != typed {
                options.removeAll { $0 == name }
                options.insert(name, at: 1)
                if result.replacement == nil, spelling != .both, !uncapitalized.contains(lower) { return (options, 1) }
            }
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
        switch correctors[language]?.lexicon.spelling(of: word) {
        case .name: return Self.capitalized(word)
        case .abbreviation: return word.uppercased()
        default: break
        }
        let isPronoun = language == .english && (word == "i" || word.hasPrefix("i'"))
        if letters.first?.isUppercase == true || isPronoun {
            return word.prefix(1).uppercased() + word.dropFirst()
        }
        return word
    }

    /// Нью-Йорк, but Ростов-на-Дону.
    private static func capitalized(_ word: String) -> String {
        word.split(separator: "-", omittingEmptySubsequences: false)
            .map { $0 == "на" ? String($0) : $0.prefix(1).uppercased() + $0.dropFirst() }
            .joined(separator: "-")
    }

    private func step(_ direction: Int) {
        notice = nil
        if target.hasSelection { return }
        switch state {
        case .composing(let taps):
            let text = target.textBeforeCursor
            let typed = String(taps.map(\.character))
            if var old = recall(in: text), old.word == typed {
                target.insert(" ")
                old.trailing = " "
                state = .committed(old)
            } else if text.hasSuffix(typed), revisePrevious(direction, before: taps) {
                return finish()
            } else {
                commit(taps, trailing: " ")
            }
        case .idle: state = lastChoice(in: target.textBeforeCursor)
        case .committed, .punctuation: break
        }
        turn(direction)
        finish()
    }

    /// Changes the word or mark before the word being typed. False if there is none.
    private func revisePrevious(_ direction: Int, before taps: [Tap]) -> Bool {
        let typed = String(taps.map(\.character))
        let choice = lastChoice(in: String(target.textBeforeCursor.dropLast(typed.count)))
        if case .idle = choice { return false }
        state = choice
        let endedSentence = endsSentence
        turn(direction, followedBy: typed)
        previous = state
        previousAge = 0
        var taps = taps
        // "Да, но" becomes "Да. Но", and back.
        if endsSentence != endedSentence, capitalization == .sentences, taps.dropFirst().allSatisfy({ $0.character.isLowercase }) {
            let first = String(taps[0].character)
            taps[0].character = Character(endsSentence ? first.uppercased() : first.lowercased())
            replace(typed, with: String(taps.map(\.character)))
        }
        state = .composing(taps)
        return true
    }

    private var endsSentence: Bool {
        guard case .punctuation(let index, _) = state, let mark = Self.punctuation[index].last else { return false }
        return Self.sentenceEnds.contains(mark)
    }

    private func turn(_ direction: Int, followedBy tail: String = "") {
        switch state {
        case .committed(let commit):
            let next = commit.selected + direction
            // Drawn words come from the dictionary, so there is nothing to teach.
            if next < 0 { if !commit.isGlided { toggleLearned(commit.word) } } else { select(next, followedBy: tail) }
        case .punctuation(let index, _):
            let count = Self.punctuation.count
            select((index + direction + count) % count, followedBy: tail)
        case .idle, .composing: break
        }
    }

    private func toggleLearned(_ word: String) {
        guard let words = personal[language] else { return }
        prepared = nil
        if words.contains(word) {
            words.forget(word)
            notice = "Забыто \(word.lowercased())"
        } else {
            words.learn(word)
            notice = "Выучено \(word.lowercased())"
        }
    }

    /// `tail` is what has been typed after the word or mark; it stays.
    private func select(_ index: Int, followedBy tail: String = "") {
        switch state {
        case .committed(var commit):
            guard commit.options.indices.contains(index), index != commit.selected else { return }
            let old = commit.word + commit.trailing + tail
            guard target.textBeforeCursor.hasSuffix(old) else { state = .idle; return }
            commit.selected = index
            replace(old, with: commit.word + commit.trailing + tail)
            let lower = commit.word.lowercased()
            accepted.insert(lower)
            if commit.word == lower { uncapitalized.insert(lower) } else { uncapitalized.remove(lower) }
            history = history.suffix(30) + [commit]
            state = .committed(commit)
        case .punctuation(let current, let trailing):
            guard Self.punctuation.indices.contains(index), index != current else { return }
            let old = Self.punctuation[current] + trailing + tail
            guard target.textBeforeCursor.hasSuffix(old) else { state = .idle; return }
            replace(old, with: Self.punctuation[index] + trailing + tail)
            state = .punctuation(index, trailing: trailing)
        case .idle, .composing: break
        }
    }

    /// The word or mark at the end of `text`, ready to be revised.
    private func lastChoice(in text: String) -> State {
        if let old = recall(in: text) { return .committed(old) }
        let trailing = text.hasSuffix(" ") ? " " : ""
        let word = trailingWord(of: String(text.dropLast(trailing.count)))
        guard !word.isEmpty else { return mark(at: text) }
        let taps = word.map { Tap($0) }
        return .committed(Committed(typed: taps, options: options(for: taps).0, selected: 0, trailing: trailing))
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
        updatePredictions()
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
        case .composing:
            bar = bar(for: previous)
            bar.age = previousAge
        case .committed, .punctuation: bar = bar(for: state)
        }
    }

    private func bar(for state: State) -> Bar {
        switch state {
        case .idle, .composing: return Bar()
        case .committed(let commit): return Bar(items: commit.options, selected: commit.selected)
        case .punctuation(let index, _): return Bar(items: Self.punctuation, selected: index)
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
