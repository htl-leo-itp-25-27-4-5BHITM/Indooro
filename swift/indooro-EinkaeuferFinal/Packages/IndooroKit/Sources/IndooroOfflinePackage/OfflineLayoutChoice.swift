import Foundation

/// Which stored layout copy to apply when the server cannot be reached (design D7).
public enum OfflineLayoutChoice: Equatable, Sendable {
    case package
    case layoutCache
    case none

    /// The package wins when it is valid and not older than the cache copy. A package with unknown time
    /// loses against an existing cache copy and is used when there is none.
    public static func choose(cacheSavedAt: Date?, packageConfirmedAt: Date?, packageValid: Bool) -> OfflineLayoutChoice {
        guard packageValid else { return cacheSavedAt == nil ? .none : .layoutCache }
        guard let cache = cacheSavedAt else { return .package }
        guard let confirmed = packageConfirmedAt else { return .layoutCache }
        return confirmed >= cache ? .package : .layoutCache
    }
}
