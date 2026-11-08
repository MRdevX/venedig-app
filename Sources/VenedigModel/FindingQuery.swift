import Foundation

public extension Finding {
    func matches(_ query: String) -> Bool {
        query.isEmpty
            || name.localizedCaseInsensitiveContains(query)
            || detail.localizedCaseInsensitiveContains(query)
            || url.path.localizedCaseInsensitiveContains(query)
    }
}
