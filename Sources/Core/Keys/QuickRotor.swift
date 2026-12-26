// SPDX-License-Identifier: GPL-3.0-or-later
// VoiceOver's rotor, one for every way of turning it: two fingers on the trackpad (Trackpad.swift), VO-Command with
// Left and Right, and Quick Nav's Right and Up or Left and Up together (ArrowQuickNav). A flick up or down, VO-Command
// with Up and Down, and Quick Nav's Up and Down move by the kind chosen. In VoiceOver's own tables the trackpad's turn
// is Quick Nav's command (SCRInvertedT, macOS 27.3); here each way had a list and a choice of its own until 27 Dec 2026.
// The speech settings are VO-Command-Shift with the arrows, as Apple's guide has them now (17 Oct 2026: "VO Command
// Shift Left and Right, whilst VO Command is the rotor").
import Foundation
import ApplicationServices
import TurnOverAX

public enum QuickRotor {
    /// Where a kind is offered: `found` only where the page or document has one, `window` only off a page.
    nonisolated public enum Place: Sendable { case everywhere, found, window }

    nonisolated package struct Kind: Sendable {
        /// Its name in code, and in the log.
        package let name: String
        package let place: Place
        /// The kind of quick navigation that finds it on a page (BrowseModeDocument's tables).
        var page: String?
        /// The commands an app's documents or a text field have for it (Word, Pages).
        var next: String?, previous: String?
    }
    nonisolated package static let kinds: [Kind] = [
        Kind(name: "characters", place: .everywhere),
        Kind(name: "words", place: .everywhere),
        Kind(name: "lines", place: .everywhere),
        Kind(name: "headings", place: .found, page: "Heading", next: "nextHeading", previous: "previousHeading"),
        Kind(name: "links", place: .found, page: "Link"),
        Kind(name: "form controls", place: .found, page: "Control"),
        Kind(name: "text fields", place: .found, page: "TextField"),
        Kind(name: "buttons", place: .found, page: "Button"),
        Kind(name: "check boxes", place: .found, page: "CheckBox"),
        Kind(name: "tables", place: .found, page: "Table", next: "nextTable", previous: "previousTable"),
        Kind(name: "landmarks", place: .found, page: "Landmark"),
        Kind(name: "lists", place: .found, page: "List"),
        Kind(name: "images", place: .found, page: "Graphic"),
        Kind(name: "frames", place: .found, page: "Frame"),
        Kind(name: "comments", place: .found, next: "nextComment", previous: "previousComment"),
        Kind(name: "tracked changes", place: .found, next: "nextRevision", previous: "previousRevision"),
        Kind(name: "misspelled words", place: .found, page: "SpellingError", next: "nextSpellingError", previous: "previousSpellingError"),
        Kind(name: "pages", place: .found, next: "nextPage", previous: "previousPage"),
        Kind(name: "window spots", place: .window),
    ]

    // MARK: - Which kind

    nonisolated private static func offers(_ kind: String, onPage: Bool, has: (String) -> Bool) -> Bool {
        switch kinds.first(where: { $0.name == kind })?.place {
        case .everywhere: return true
        case .window: return !onPage
        case .found: return has(kind)
        case nil: return false
        }
    }
    /// The kind in use: the one chosen, or lines where that one isn't offered (window spots, on a page). Pure.
    nonisolated package static func kind(chosen: String, onPage: Bool, has: (String) -> Bool) -> String {
        offers(chosen, onPage: onPage, has: has) ? chosen : "lines"
    }
    /// The kind one step on, past those there are none of here. `has` is asked only as far as the step goes. Pure.
    nonisolated package static func step(from chosen: String, forward: Bool, onPage: Bool, has: (String) -> Bool) -> String {
        let names = kinds.map(\.name)
        var at = names.firstIndex(of: kind(chosen: chosen, onPage: onPage, has: has)) ?? 0
        for _ in names {
            at = (at + (forward ? 1 : names.count - 1)) % names.count
            if offers(names[at], onPage: onPage, has: has) { break }
        }
        return names[at]
    }

    /// Kept when the place doesn't offer it, so going back to a page finds it again.
    package static var chosen = "lines"
    private static var onPage: Bool { API.focusTreeInterceptor != nil }

    private static func pageKind(_ kind: Kind) -> BrowseModeDocument.QuickNavType? {
        kind.page.flatMap { name in (BrowseModeDocument.voiceOverQuickNav + BrowseModeDocument.quickNav).first { $0.name == name } }
    }

    /// Whether there is one of these to go to (26 Dec 2026: headings, links and tables were offered in windows with
    /// none). On a page the page is asked (under a millisecond a kind); one that doesn't answer keeps the kind. Off a
    /// page, and in a page's text field, only where there are commands for them (Word), as VoiceOver's rotor has them
    /// only on the web.
    private static func hasHere(_ name: String) -> Bool {
        guard let kind = kinds.first(where: { $0.name == name }) else { return false }
        let page = API.focusTreeInterceptor
        // The page first: it has a "next heading" command whether or not it has a heading.
        if let page, !page.passThrough, let q = pageKind(kind) { return pageHas(page, q.searchKey) }
        if let next = kind.next, ScriptHandler.findScript(named: next) != nil { return true }
        guard let page, let q = pageKind(kind) else { return false }
        return pageHas(page, q.searchKey)
    }
    /// Tests answer for a page of their own.
    package static var pageHas: (BrowseModeDocument, String) -> Bool = { page, key in page.pageSilent || page.bridge.contains(key: key) != false }

    /// The next or previous kind of those there are here, said.
    public static func step(_ by: Int) {
        chosen = step(from: chosen, forward: by > 0, onPage: onPage, has: hasHere)
        landed()
        Log.io("rotor: \(chosen)")
        Speech.cancel()
        Tones.rotorMoved(forward: by > 0)
        // Outside text the lines are the items above and below, which VoiceOver's rotor calls Navigation.
        Speech.speakMessage(chosen == "lines" && !inText ? String(localized: "navigation", comment: "A group of commands in the key list") : spoken(chosen))
    }

    /// A kind as spoken (the names stay English: they are the table's keys).
    package static func spoken(_ kind: String) -> String {
        switch kind {
        case "characters": return String(localized: "characters", comment: "A trackpad rotor kind")
        case "words": return String(localized: "words", comment: "A trackpad rotor kind")
        case "lines": return String(localized: "lines", comment: "A trackpad rotor kind")
        case "headings": return String(localized: "headings", comment: "A rotor kind")
        case "links": return String(localized: "links", comment: "A rotor kind")
        case "form controls": return String(localized: "form controls", comment: "A rotor kind")
        case "text fields": return String(localized: "text fields", comment: "A rotor kind")
        case "buttons": return String(localized: "buttons", comment: "A rotor kind")
        case "check boxes": return String(localized: "check boxes", comment: "A rotor kind")
        case "tables": return String(localized: "tables", comment: "A rotor kind")
        case "landmarks": return String(localized: "landmarks", comment: "A rotor kind")
        case "lists": return String(localized: "lists", comment: "A rotor kind")
        case "images": return String(localized: "images", comment: "A rotor kind")
        case "frames": return String(localized: "frames", comment: "A trackpad rotor kind")
        case "comments": return String(localized: "comments", comment: "A rotor kind")
        case "tracked changes": return String(localized: "tracked changes", comment: "A rotor kind")
        case "misspelled words": return String(localized: "misspelled words", comment: "A rotor kind")
        case "pages": return String(localized: "pages", comment: "A rotor kind")
        case "window spots": return String(localized: "window spots", comment: "A trackpad rotor kind: the parts of a window, such as its sidebar and toolbar")
        default: return kind
        }
    }

    // MARK: - Moving by it

    /// The next or previous one of the kind in use. `press` does what a key of TurnOver's or the app's does: the
    /// trackpad types it; from a key it is run here, with the keys that asked for it still down.
    public static func move(forward: Bool, press: @MainActor (String) -> Void = run) {
        let name = kind(chosen: chosen, onPage: onPage, has: hasHere)
        switch name {
        // VO-Down and VO-Up: the line in text or on a page, elsewhere the item below or above. An arrow sent to the
        // app moved the selection in a list and opened folders in a tree (26 Dec 2026); VoiceOver's only moves its cursor.
        case "lines": press(forward ? "turnover+downArrow" : "turnover+upArrow")
        case "window spots": press(forward ? "turnover+]" : "turnover+[")
        case "characters", "words":
            let word = name == "words"
            if !inText { readItem(byWord: word, forward: forward) }
            else if let page = API.focusTreeInterceptor, !page.passThrough { step(page, word ? .word : .character, forward: forward) }
            else { press((word ? "option+" : "") + (forward ? "rightArrow" : "leftArrow")) }
        default:
            guard let kind = kinds.first(where: { $0.name == name }) else { return }
            let page = API.focusTreeInterceptor
            // A text field's own command (misspelled words) before the page's, while the keyboard is in the field.
            if page == nil || page?.passThrough == true || pageKind(kind) == nil, let command = forward ? kind.next : kind.previous,
               let script = ScriptHandler.findScript(named: command), let key = KeyboardGesture(identifier: "kb:turnover+command+\(forward ? "downArrow" : "upArrow")") {
                script.handler(key)
            } else if let page, let q = pageKind(kind) {
                if page.passThrough { page.setPassThrough(false, announce: true) }
                page.quickNav(q, forward: forward)
            } else { Tones.edge() }
        }
    }

    /// A key's command here, or the key itself to the app where it has none.
    public static func run(_ key: String) {
        guard let g = KeyboardGesture(identifier: normalizeGestureIdentifier("kb:" + key)) else { return }
        if let script = ScriptHandler.findScript(for: g) { script.handler(g) } else { g.send() }
    }

    // MARK: - Characters and words

    /// The cursor is in text that arrows move through: a page being browsed, or the text the keyboard is in.
    private static var inText: Bool {
        if let page = API.focusTreeInterceptor, !page.passThrough, ObjectNavigator.shared.isWithin(page.webArea) { return true }
        guard let f = API.focusObject, f.hasNavigableText else { return false }
        return ObjectNavigator.shared.element == nil || ObjectNavigator.shared.isWithin(f.element)
    }

    /// Where the last character or word left the page's cursor. Anywhere else, something else has moved it.
    private static var stepped: (page: ObjectIdentifier, position: Int)?
    private static var itemText: (element: AXUIElement, text: ItemText)?

    /// The cursor has been put somewhere afresh: characters and words begin again there.
    package static func landed() { stepped = nil; itemText = nil }

    /// A character or word on a page. The first one forward after landing on something is the first it has: it went on
    /// to the second one, and the first was never heard (26 Dec 2026).
    package static func step(_ page: BrowseModeDocument, _ unit: TextUnit, forward: Bool) {
        let going = stepped.map { $0.page == ObjectIdentifier(page) && $0.position == page.position } ?? false
        if going || !forward || !readHere(page, unit) { page.move(unit, forward ? 1 : -1) }
        stepped = (ObjectIdentifier(page), page.position)
    }

    /// False where there is none here (white space alone).
    private static func readHere(_ page: BrowseModeDocument, _ unit: TextUnit) -> Bool {
        guard let here = page.caretInfo() else { return false }
        here.expand(unit)
        guard !here.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        SayAll.stop()
        Speech.cancel()
        page.speakUnit(unit)
        return true
    }

    /// An item's own text, without its role and states ("Send", not "Send, button"), as the words of it are gone through.
    package static func ownText(_ e: AXUIElement) -> String {
        let item = ObjectFactory.make(e)
        let secure = e.string(kAXSubroleAttribute) == "AXSecureTextField"
        var parts: [String] = []
        for part in [item.name, secure ? "" : item.value ?? ""] where !part.isEmpty && !parts.contains(part) { parts.append(part) }
        return parts.isEmpty ? ObjectNavigator.words(e) : parts.joined(separator: " ")
    }

    /// The characters or words of the item in the cursor, which stays on it: the next item is the one after it still.
    private static func readItem(byWord: Bool, forward: Bool) {
        guard let e = ObjectNavigator.shared.element else { Tones.edge(); return }
        let words = ownText(e)
        var at = itemText.flatMap { CFEqual($0.element, e) && $0.text.string == words ? $0.text : nil } ?? ItemText(words)
        let unit = at.step(byWord: byWord, forward: forward)
        itemText = (e, at)
        guard let unit else { Tones.edge(); return }
        Speech.cancel()
        if byWord { Speech.speakText(unit) } else { Speech.speakSpelling(unit) }
    }
}

/// Going through an item's own words a character or a word at a time, without a key sent to the app.
nonisolated public struct ItemText {
    public let string: String
    private var at: Range<String.Index>?

    public init(_ string: String) { self.string = string }

    /// The next or previous one, or nil at the end (the place is kept).
    public mutating func step(byWord: Bool, forward: Bool) -> String? {
        let units = byWord ? string.split(whereSeparator: \.isWhitespace).map { $0.startIndex..<$0.endIndex }
                           : string.indices.map { $0..<string.index(after: $0) }
        let next: Range<String.Index>?
        if let at { next = forward ? units.first { $0.lowerBound >= at.upperBound } : units.last { $0.upperBound <= at.lowerBound } }
        else { next = forward ? units.first : nil }
        guard let next else { return nil }
        at = next
        return String(string[next])
    }
}
