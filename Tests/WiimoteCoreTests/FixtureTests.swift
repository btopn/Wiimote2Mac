import XCTest
@testable import WiimoteCore

/// Replays recordings made on the real Wiimote and guitar. Under each spoken prompt the person
/// pressed that one control, so somewhere in the section it must appear alone.
final class FixtureTests: XCTestCase {
    func guitarStates(_ section: Fixture.Section) -> [GuitarState] {
        section.reports.compactMap { report in
            if case let .data(_, _, ext) = report { return GuitarState(ext: ext) }
            return nil
        }
    }

    func testGuitarFixtureMatchesLabels() throws {
        let sections = try Fixture.load("guitar")
        func only(_ change: (inout GuitarState) -> Void) -> GuitarState {
            var s = GuitarState.idle; change(&s); return s
        }
        let expected: [String: GuitarState] = [
            "green": only { $0.frets = [.green] }, "red": only { $0.frets = [.red] },
            "yellow": only { $0.frets = [.yellow] }, "blue": only { $0.frets = [.blue] },
            "orange": only { $0.frets = [.orange] },
            "strum up": only { $0.strumUp = true }, "strum down": only { $0.strumDown = true },
            "plus": only { $0.plus = true }, "minus": only { $0.minus = true },
        ]
        XCTAssertEqual(Set(sections.map(\.label)).intersection(expected.keys).count, expected.count)
        for section in sections {
            guard var want = expected[section.label] else { continue }
            let found = guitarStates(section).contains { state in
                want.whammy = state.whammy      // whammy rests at 15 or 16 depending on the moment
                return state == want
            }
            XCTAssertTrue(found, "no report under '\(section.label)' shows only that control")
        }
    }

    func testGuitarFixtureRestIsIdle() throws {
        let rest = try XCTUnwrap(try Fixture.load("guitar").first { $0.label == "rest" })
        let states = guitarStates(rest)
        XCTAssertFalse(states.isEmpty)
        XCTAssertTrue(states.allSatisfy { $0.frets.isEmpty && !$0.strumUp && !$0.strumDown && !$0.plus && !$0.minus })
        XCTAssertTrue(states.allSatisfy { $0.whammy < KeyMapper.whammyOff }, "resting whammy must read as released")
    }

    func testGuitarFixtureWhammyCrossesThreshold() throws {
        let whammy = try XCTUnwrap(try Fixture.load("guitar").first { $0.label == "whammy" })
        XCTAssertGreaterThanOrEqual(guitarStates(whammy).map(\.whammy).max() ?? 0, KeyMapper.whammyOn)
    }

    func testGuitarFixtureNeverPressesWiimoteButtons() throws {
        for section in try Fixture.load("guitar") {
            for report in section.reports {
                if case let .data(buttons, _, _) = report { XCTAssertEqual(buttons, [], section.label) }
            }
        }
    }

    func testWiimoteFixtureMatchesLabels() throws {
        let sections = try Fixture.load("wiimote")
        let expected: [String: CoreButtons] = [
            "left": .left, "right": .right, "up": .up, "down": .down, "A": .a, "B": .b,
            "minus": .minus, "home": .home, "plus": .plus, "1": .one, "2": .two,
        ]
        XCTAssertEqual(Set(sections.map(\.label)).intersection(expected.keys).count, expected.count)
        for section in sections {
            guard let want = expected[section.label] else { continue }
            let found = section.reports.contains { report in
                if case let .data(buttons, _, _) = report { return buttons == want }
                return false
            }
            XCTAssertTrue(found, "no report under '\(section.label)' shows only that button")
        }
    }
}
