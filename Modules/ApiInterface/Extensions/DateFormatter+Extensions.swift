import Dependencies
import Foundation

public extension DateFormatter {

    convenience init(dateFormat: String) {
        self.init()
        // Without these the device's settings reach a fixed format: with 24-hour time off, iOS
        // rejects `HH` past 12, and a Buddhist or Japanese calendar reads `yyyy` as its own era.
        self.locale = Locale(identifier: "en_US_POSIX")
        self.calendar = Calendar(identifier: .iso8601)
        self.dateFormat = dateFormat
        self.timeZone = Dependency(\.timeZone).wrappedValue
    }

    static let createdDate: DateFormatter = .init(dateFormat: "yyyy-MM-dd")
    static let filterRule: DateFormatter = .init(dateFormat: "yyyy-MM-dd")
}
