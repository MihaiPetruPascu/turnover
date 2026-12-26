// SPDX-License-Identifier: GPL-3.0-or-later
// The trackpad's gestures in the Mac style, as VoiceOver has them: what a line from the helper means. Telling the
// gestures apart is the helper's own self-test.
import Foundation
import CoreGraphics
import TurnOverCore

func trackpadGestureTests() {
    test("trackpad: a tap and a double-tap carry where they were, other lines are left as they are") {
        let tap = Trackpad.parse("G tap 1 0.250 0.400")
        expect(tap.gesture, "G tap 1", "the gesture")
        check(tap.place == CGPoint(x: 0.25, y: 0.4), "the place: \(String(describing: tap.place))")
        expect(Trackpad.parse("G double-tap 2 0.512 0.930").gesture, "G double-tap 2", "a double-tap")
        for line in ["G tap 2", "G split-tap 1", "G scrub", "R cw", "E 0.500 0.500", "E end"] {
            expect(Trackpad.parse(line).gesture, line, "unchanged")
            check(Trackpad.parse(line).place == nil, "\(line) has no place")
        }
    }
    test("trackpad: a flick up or down changes an item with a value, and only that") {
        let both = ["AXIncrement", "AXDecrement"]
        expect(Trackpad.adjustment(for: "G flick-up 1", role: "AXSlider", actions: both), "AXIncrement", "up is more")
        expect(Trackpad.adjustment(for: "G flick-down 1", role: "AXIncrementor", actions: both), "AXDecrement", "down is less")
        expect(Trackpad.adjustment(for: "G flick-right 1", role: "AXSlider", actions: both), nil, "right is the next item")
        expect(Trackpad.adjustment(for: "G flick-up 1", role: "AXStaticText", actions: both), nil, "text moves by the rotor")
        expect(Trackpad.adjustment(for: "G flick-up 1", role: "AXSlider", actions: ["AXPress"]), nil, "a slider that cannot be changed")
    }
    test("trackpad: three fingers scroll as on an iPhone, the content going with them, a page at a time") {
        let way = { (g: String) in Trackpad.scrolling(for: g).map { "\($0.sideways ? "sideways" : "down the page") \($0.forward ? "on" : "back")" } }
        expect(way("G flick-up 3"), "down the page on", "up")
        expect(way("G flick-down 3"), "down the page back", "down")
        expect(way("G flick-left 3"), "sideways on", "left")
        expect(way("G flick-right 3"), "sideways back", "right")
        expect(way("G flick-up 1"), nil, "one finger doesn't scroll")
        check(abs(Trackpad.pageStep(showing: 100, content: 1000) - 0.1) < 0.0001, "a tenth of the way: \(Trackpad.pageStep(showing: 100, content: 1000))")
        expect(Trackpad.pageStep(showing: 100, content: 110), 1, "a little more than a page: to the end")
        expect(Trackpad.pageStep(showing: nil, content: 1000), 0.25, "a size not known")
        expect(Trackpad.pageStep(showing: 100, content: 100), 0.25, "nothing more than what shows")
    }
    test("trackpad: one finger right and left are the next and previous item") {
        expect(Trackpad.key(for: "G flick-right 1", windows: false), "turnover+rightArrow", "right")
        expect(Trackpad.key(for: "G flick-left 1", windows: false), "turnover+leftArrow", "left")
    }
    test("trackpad: with Shift a drag keeps to a line, and no gesture is the rotor's") {
        for flick in ["G flick-down 1", "G flick-up 1", "G flick-left 1", "G flick-right 1", "E 0.500 0.500"] {
            check(Trackpad.meaning(of: flick, shift: true, other: false) == .alongLine, "Shift, \(flick)")
            check(Trackpad.meaning(of: flick, shift: false, other: false) == .asUsual, "nothing held, \(flick)")
        }
        for other in ["R cw", "G flick-down 3", "G flick-right 2", "G double-tap 1"] {
            check(Trackpad.meaning(of: other, shift: true, other: false) == .nothing, "Shift, \(other)")
        }
        check(Trackpad.meaning(of: "G flick-down 1", shift: false, other: true) == .nothing, "Command and a flick")
        check(Trackpad.meaning(of: "E 0.500 0.500", shift: false, other: true) == .asUsual, "Command and a drag")
        check(Trackpad.meaning(of: "E end", shift: true, other: false) == .asUsual, "the finger lifted")
        expect(Trackpad.parse("G flick-down 1 0.300 0.400").gesture, "G flick-down 1", "a flick with its place")
    }
    test("trackpad: a turn with Control is the voice's rate, with Option its pitch, with Command its volume") {
        func turn(_ line: String, _ held: CGEventFlags) -> String? { Trackpad.speechTurn(line, held: held).map { "\($0.setting) \($0.by)" } }
        expect(turn("R cw", .maskControl), "rate 1", "Control, clockwise")
        expect(turn("R ccw", .maskControl), "rate -1", "Control, anticlockwise")
        expect(turn("R cw", .maskAlternate), "pitch 1", "Option")
        expect(turn("R ccw", .maskCommand), "volume -1", "Command")
        expect(turn("R cw", []), nil, "nothing held: the rotor")
        expect(turn("R cw", .maskShift), nil, "Shift")
        expect(turn("R cw", [.maskControl, .maskCommand]), nil, "two keys")
        expect(turn("R cw", [.maskControl, .maskAlternate]), nil, "Control and Option turn the commands on and off")
        expect(turn("G flick-right 1", .maskControl), nil, "a flick")
    }
    test("trackpad: the line is the one the finger set off along") {
        var line = TouchLine()
        let at = { (x: Double, y: Double) in CGPoint(x: x, y: y) }
        expect(line.follow(at(0.2, 0.5)), at(0.2, 0.5), "where it began")
        expect(line.follow(at(0.21, 0.52)), at(0.2, 0.5), "not far enough to know the way")
        expect(line.follow(at(0.22, 0.3)), at(0.2, 0.3), "down: the place across is kept")
        expect(line.follow(at(0.6, 0.2)), at(0.2, 0.2), "still down")
        line = TouchLine()
        _ = line.follow(at(0.2, 0.5))
        expect(line.follow(at(0.4, 0.55)), at(0.4, 0.5), "across: the height is kept")
    }
    test("trackpad: a modifier of a key TurnOver posted is not one the hand holds") {
        let posted = HeldModifiers.held(pressed: [], system: .maskAlternate)
        check(!posted.shift && !posted.other, "Option left behind by Option Right Arrow")
        let shift = HeldModifiers.held(pressed: .maskShift, system: .maskShift)
        check(shift.shift && !shift.other, "Shift held")
        check(HeldModifiers.held(pressed: .maskShift, system: [.maskShift, .maskAlternate]).other == false, "Shift held, Option left behind")
        check(HeldModifiers.held(pressed: .maskCommand, system: []).other == false, "a release that was missed")
    }
}
