import Foundation

public enum DocumentAISuggestionsError: Error, Equatable, Sendable {
    case notEnabled
    case forbidden
    case timedOut
    case failed
}

extension DocumentAISuggestionsError: LocalizedError {

    public var errorDescription: String? {
        switch self {
        case .notEnabled:
            String(localized: .aiSuggestionsNotEnabled)
        case .forbidden:
            String(localized: .aiSuggestionsForbidden)
        case .timedOut:
            String(localized: .aiSuggestionsTimedOut)
        case .failed:
            String(localized: .aiSuggestionsFailed)
        }
    }
}
