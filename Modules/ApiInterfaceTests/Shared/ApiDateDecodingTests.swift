@testable import ApiInterface

import Dependencies
import Foundation
import Testing
import TestSupport

@Suite(
    .testDependencies()
)
struct ApiDateDecodingTests {

    private struct Payload: Decodable {
        let date: Date
    }

    private func decode(_ value: String, timeZone: TimeZone = .gmt) throws -> Date {
        try withDependencies {
            $0.timeZone = timeZone
        } operation: {
            let decoder = JSONDecoder()
            decoder.configureForApi()
            return try decoder.decode(Payload.self, from: Data(#"{"date": "\#(value)"}"#.utf8)).date
        }
    }

    // The timestamp from issue #152: past noon, six fractional digits and an offset.
    @Test
    func decodesAnAfternoonTimestamp() throws {
        let date = try decode("2026-12-19T21:12:34.123456+01:00")
        #expect(date == Date(timeIntervalSince1970: 1_797_711_154.123))
    }

    @Test(arguments: [
        ("2026-12-19T21:12:34+01:00", 1_797_711_154.0),
        ("2026-12-19T21:12:34.1+01:00", 1_797_711_154.1),
        ("2026-12-19T21:12:34.123+01:00", 1_797_711_154.123),
        ("2026-12-19T21:12:34.123456789+01:00", 1_797_711_154.123),
        ("2026-12-19T20:12:34.123456Z", 1_797_711_154.123),
    ])
    func decodesAnyFractionLength(value: String, expected: TimeInterval) throws {
        #expect(try decode(value) == Date(timeIntervalSince1970: expected))
    }

    @Test
    func decodesADayAtMidnightInTheUsersTimeZone() throws {
        let berlin = try #require(TimeZone(identifier: "Europe/Berlin"))
        #expect(try decode("2026-12-19", timeZone: berlin) == Date(timeIntervalSince1970: 1_797_634_800))
    }

    // The offline refresh gate compares a fresh `modified` with one read back from disk in whole
    // milliseconds: a decoder keeping microseconds would re-download every offline PDF on every
    // refresh.
    @Test
    func survivesTheOfflineRoundTrip() throws {
        let date = try decode("2026-12-19T21:12:34.987654+01:00")
        let stored = try JSONEncoder.offlineEncoder.encode([date])
        #expect(try JSONDecoder.offlineDecoder.decode([Date].self, from: stored) == [date])
    }

    // Locale.current cannot be swapped in a test, so these pin what keeps it out.
    @Test(arguments: [DateFormatter.createdDate, .filterRule, .init(dateFormat: "HH")])
    func ignoresTheDevicesLocaleAndCalendar(formatter: DateFormatter) {
        #expect(formatter.locale.identifier == "en_US_POSIX")
        #expect(formatter.calendar.identifier == .iso8601)
    }
}
