@testable import Components

import Foundation
import Testing
import TestSupport

@Suite(
    .testDependencies()
)
struct DateFormatterTests {

    // `createdDate` is also what an upload sends as `created`: a Buddhist calendar would send 2569.
    @Test
    func createdDateIgnoresTheDevicesLocaleAndCalendar() {
        #expect(DateFormatter.createdDate.locale.identifier == "en_US_POSIX")
        #expect(DateFormatter.createdDate.calendar.identifier == .iso8601)
    }
}
