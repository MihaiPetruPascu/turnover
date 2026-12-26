// SPDX-License-Identifier: GPL-3.0-or-later
// The one rotor of the trackpad, VO-Command with the arrows and Quick Nav.
import Foundation
import TurnOverCore
import TurnOverAX
import AXFixtures

func quickRotorTests() {
    let page = Set(QuickRotor.kinds.filter { $0.place == .found }.map(\.name))
    func round(_ forward: Bool, onPage: Bool, _ here: Set<String>) -> [String] {
        var at = "lines", seen: [String] = []
        repeat { at = QuickRotor.step(from: at, forward: forward, onPage: onPage) { here.contains($0) }; seen.append(at) } while at != "lines" && seen.count < 40
        return seen
    }
    test("rotor: only what is there is offered, and it goes round") {
        expect(round(true, onPage: false, []), ["window spots", "characters", "words", "lines"], "a window")
        expect(round(false, onPage: false, []), ["words", "characters", "window spots", "lines"], "a window, the other way")
        expect(round(true, onPage: true, ["links", "headings"]), ["headings", "links", "characters", "words", "lines"], "a page with headings and links")
        expect(round(true, onPage: true, []), ["characters", "words", "lines"], "a page of plain text")
        expect(round(true, onPage: true, page).count, QuickRotor.kinds.count - 1, "a page with everything: all but window spots")
    }
    test("rotor: a kind chosen where it isn't offered is lines there, and itself again on the page") {
        expect(QuickRotor.kind(chosen: "headings", onPage: false) { _ in false }, "lines", "a window without headings")
        expect(QuickRotor.kind(chosen: "headings", onPage: true) { $0 == "headings" }, "headings", "back on the page")
        expect(QuickRotor.kind(chosen: "window spots", onPage: true) { _ in true }, "lines", "window spots, on a page")
    }
    test("rotor: every kind has its words, and each is there once") {
        expect(Set(QuickRotor.kinds.map(\.name)).count, QuickRotor.kinds.count, "names")
        expect(Set(QuickRotor.kinds.map { QuickRotor.spoken($0.name) }).count, QuickRotor.kinds.count, "words")
    }
    test("rotor: an item's words and characters, and its ends") {
        var text = ItemText("New Folder, group")
        expect(text.step(byWord: true, forward: false), nil, "nothing before the start")
        expect([true, true, true, true, false].map { text.step(byWord: true, forward: $0) }, ["New", "Folder,", "group", nil, "Folder,"], "words")
        expect(text.step(byWord: false, forward: false), " ", "the character before the word")
        expect(text.step(byWord: false, forward: false), "w", "and on")
        var empty = ItemText("")
        expect(empty.step(byWord: false, forward: true), nil, "no words")
    }
    test("rotor: an item's words are its text, not its role, and never a password") {
        AXReplay.load(.init(app: "Items", bundle: "test.rotor.items", recorded: "synthetic", root: 0, application: nil, focus: 0, nodes: [
            .init(id: 0, attrs: ["AXRole": .string("AXWindow"), "AXChildren": .elements([1, 2, 3])]),
            .init(id: 1, attrs: ["AXRole": .string("AXButton"), "AXTitle": .string("Send now"), "AXParent": .element(0)]),
            .init(id: 2, attrs: ["AXRole": .string("AXStaticText"), "AXValue": .string("New Folder"), "AXParent": .element(0)]),
            .init(id: 3, attrs: ["AXRole": .string("AXTextField"), "AXSubrole": .string("AXSecureTextField"), "AXTitle": .string("Password"), "AXValue": .string("hidden"), "AXParent": .element(0)]),
        ]))
        defer { AXReplay.unload() }
        expect(QuickRotor.ownText(AXReplay.element(1)), "Send now", "a button")
        expect(QuickRotor.ownText(AXReplay.element(2)), "New Folder", "a text")
        check(!QuickRotor.ownText(AXReplay.element(3)).contains("hidden"), "a password field")
    }
    /// A page with a heading, two texts and a button, and what is said there.
    func onPage(_ body: @MainActor (BrowseModeDocument, NSString, () -> String) -> Void) {
        AXReplay.load(.init(app: "Rotor", bundle: "test.rotor.page", recorded: "synthetic", root: 0, application: nil, focus: 0, nodes: [
            .init(id: 0, attrs: ["AXRole": .string("AXWebArea"), "AXURL": .url("https://example.com/rotor"), "AXChildren": .elements([1, 2, 3])]),
            .init(id: 1, attrs: ["AXRole": .string("AXStaticText"), "AXValue": .string("Alpha beta"), "AXParent": .element(0)]),
            .init(id: 2, attrs: ["AXRole": .string("AXHeading"), "AXValue": .number(2), "AXParent": .element(0), "AXChildren": .elements([20])]),
            .init(id: 20, attrs: ["AXRole": .string("AXStaticText"), "AXValue": .string("Title"), "AXParent": .element(2)]),
            .init(id: 3, attrs: ["AXRole": .string("AXStaticText"), "AXValue": .string("Gamma delta epsilon"), "AXParent": .element(0)]),
        ]))
        let sink = Speech.sink, chosen = QuickRotor.chosen
        var said = ""
        Speech.sink = { said += $0 + " " }
        let root = AXReplay.element(0)
        let buffer = WebBuffer(webArea: root)
        let page = BrowseModeDocument(webArea: root, buffer: buffer)
        waitForBuffer(buffer)
        BrowseModeHandler.shared.adopt(page)
        API.setFocusObject(ObjectFactory.make(root), ancestors: [], interceptor: page)
        defer {
            API.setFocusObject(nil, ancestors: []); BrowseModeHandler.shared.forget(pid: root.pid)
            QuickRotor.landed(); QuickRotor.chosen = chosen; Speech.sink = sink; AXReplay.unload()
        }
        body(page, buffer.text) { defer { said = "" }; return said.trimmingCharacters(in: .whitespaces) }
    }
    test("rotor: words on a page start with the first one of what the cursor landed on") {
        onPage { page, text, said in
            page.position = text.range(of: "Gamma").location
            _ = said()
            QuickRotor.step(page, .word, forward: true)
            expect(said(), "Gamma", "the first word, not the second")
            QuickRotor.step(page, .word, forward: true)
            expect(said(), "delta", "then the second")
            QuickRotor.step(page, .word, forward: false)
            expect(said(), "Gamma", "and back")
            page.position = text.range(of: "Alpha").location
            QuickRotor.step(page, .word, forward: true)
            expect(said(), "Alpha", "moved elsewhere by a key: its first word")
        }
    }
    test("rotor: a page is asked for each kind, though it has the commands for all of them") {
        onPage { _, _, said in
            let pageHas = QuickRotor.pageHas
            defer { QuickRotor.pageHas = pageHas }
            QuickRotor.pageHas = { _, key in key == "AXHeadingSearchKey" }
            QuickRotor.chosen = "lines"
            var seen: [String] = []
            repeat { QuickRotor.step(1); seen.append(QuickRotor.chosen) } while QuickRotor.chosen != "lines" && seen.count < 40
            expect(seen, ["headings", "characters", "words", "lines"], "no tables, no misspelled words, no pages: \(said())")
        }
    }
    test("rotor: a kind chosen moves the same from the keys and from the trackpad") {
        onPage { page, text, said in
            QuickRotor.chosen = "headings"
            for way in [{ QuickRotor.move(forward: true) }, { QuickRotor.move(forward: true) { check(false, "no key is typed: \($0)") } }] as [@MainActor () -> Void] {
                page.position = 0
                way()
                expect(page.position, text.range(of: "Title").location, "on the heading: \(said())")
            }
            var typed: [String] = []
            QuickRotor.chosen = "lines"
            QuickRotor.move(forward: true) { typed.append($0) }
            QuickRotor.move(forward: false) { typed.append($0) }
            expect(typed, ["turnover+downArrow", "turnover+upArrow"], "lines: VO-Down and VO-Up")
        }
    }
}
