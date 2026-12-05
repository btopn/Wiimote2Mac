import Foundation
import XCTest
@testable import WiimoteCore

/// Recorded hardware sessions: `# label` lines followed by one hex-encoded input report per line.
enum Fixture {
    struct Section {
        let label: String
        var reports: [InputReport]
    }

    static func load(_ name: String, file: StaticString = #filePath, line: UInt = #line) throws -> [Section] {
        guard let url = Bundle.module.url(forResource: name, withExtension: "txt", subdirectory: "Fixtures") else {
            throw XCTSkip("fixture \(name).txt has not been recorded yet")
        }
        var sections: [Section] = []
        for raw in try String(contentsOf: url, encoding: .utf8).split(separator: "\n") {
            if raw.hasPrefix("# ") {
                sections.append(Section(label: String(raw.dropFirst(2)), reports: []))
            } else if !sections.isEmpty {
                let bytes = raw.split(separator: " ").compactMap { UInt8($0, radix: 16) }
                if let report = InputReport.parse(bytes) { sections[sections.count - 1].reports.append(report) }
            }
        }
        return sections
    }
}
