import Foundation

public enum OfflineSyncFailure: Equatable, Sendable {
    case unsupportedFormat(String)
    case storeMismatch
    case manifestInconsistent
    case manifestUnreadable
    case partUnreadable(OfflinePart)
    /// Three attempts ended in version drift.
    case inconsistent
    case storage(String)
    case transport(String)
}

public enum OfflineSyncOutcome: Equatable, Sendable {
    case upToDate
    case updated([OfflinePart])
    /// 404: the server has no package for the store. An existing stored set is kept.
    case notAvailable
    case offline
    case serverBusy(retryAfter: TimeInterval)
    case failed(OfflineSyncFailure)
}

/// Sync engine (design D5). Verify first, then replace the stored set as a whole; a failure never changes it.
/// One run per store at a time: a second call awaits the first.
public actor OfflinePackageSyncService {
    public static let maxAttempts = 3
    /// Fixed server value of EP-41 decision 8, used when the transport has no `Retry-After`.
    public static let defaultRetryAfter: TimeInterval = 30

    private let transport: any OfflinePackageTransport
    private let store: OfflinePackageStore
    private let hasher: any OfflineHasher
    private let clock: @Sendable () -> Date
    private var inFlight: [UUID: Task<OfflineSyncOutcome, Never>] = [:]

    public init(transport: any OfflinePackageTransport, store: OfflinePackageStore,
                hasher: any OfflineHasher = PureOfflineHasher(), clock: @escaping @Sendable () -> Date = { Date() }) {
        self.transport = transport
        self.store = store
        self.hasher = hasher
        self.clock = clock
    }

    public func sync(storeID: UUID) async -> OfflineSyncOutcome {
        if let running = inFlight[storeID] { return await running.value }
        let task = Task { await self.run(storeID: storeID) }
        inFlight[storeID] = task
        let outcome = await task.value
        inFlight[storeID] = nil
        return outcome
    }

    private enum Step { case done(OfflineSyncOutcome), drift }

    private func run(storeID: UUID) async -> OfflineSyncOutcome {
        for _ in 1...Self.maxAttempts {
            switch await attempt(storeID: storeID) {
            case .done(let outcome): return outcome
            case .drift: continue
            }
        }
        return .failed(.inconsistent)
    }

    private func attempt(storeID: UUID) async -> Step {
        let manifestData: Data
        do { manifestData = try await transport.manifest(storeID: storeID) } catch { return .done(Self.outcome(for: error)) }

        let manifest: OfflineManifest
        do { manifest = try OfflineManifestValidator(hasher: hasher).validate(manifestData, expectedStoreID: storeID) }
        catch let error as OfflineManifestError { return .done(.failed(Self.failure(for: error))) }
        catch { return .done(.failed(.manifestUnreadable)) }

        let stored = store.loadManifest(storeID: storeID)
        if stored?.packageVersion == manifest.packageVersion, store.isComplete(storeID: storeID) {
            do { try store.touchConfirmed(storeID: storeID, at: clock()) } catch { return .done(.failed(.storage("\(error)"))) }
            return .done(.upToDate)
        }

        var bytes: [OfflinePart: Data] = [:]
        var changed: [OfflinePart] = []
        for part in OfflinePart.allCases {
            let version = manifest.version(of: part)
            if stored?.version(of: part) == version,
               let reused = store.verifiedPart(storeID: storeID, part: part, expectedVersion: version) {
                bytes[part] = reused
                continue
            }
            let data: Data
            do { data = try await transport.part(storeID: storeID, part: part) } catch { return .done(Self.outcome(for: error)) }
            guard hasher.hex(of: data) == version else { return .drift }
            guard Self.isReadable(data, as: part) else { return .done(.failed(.partUnreadable(part))) }
            bytes[part] = data
            changed.append(part)
        }

        do { try store.replaceSet(storeID: storeID, manifest: manifestData, parts: bytes, confirmedAt: clock()) }
        catch { return .done(.failed(.storage("\(error)"))) }
        return .done(.updated(changed))
    }

    private static func isReadable(_ data: Data, as part: OfflinePart) -> Bool {
        switch part {
        case .layout:
            guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return false }
            return object["layout"] is [String: Any]
        case .beacons: return (try? OfflineBeaconsPart.decode(data)) != nil
        case .catalogue: return (try? OfflineCataloguePart.decode(data)) != nil
        }
    }

    private static func failure(for error: OfflineManifestError) -> OfflineSyncFailure {
        switch error {
        case .unsupportedFormat(let format): return .unsupportedFormat(format)
        case .storeMismatch: return .storeMismatch
        case .manifestInconsistent: return .manifestInconsistent
        case .unreadable, .partsInvalid: return .manifestUnreadable
        }
    }

    private static func outcome(for error: Error) -> OfflineSyncOutcome {
        guard let transportError = error as? OfflineTransportError else { return .failed(.transport("\(error)")) }
        switch transportError {
        case .notFound: return .notAvailable
        case .offline: return .offline
        case .serverBusy(let retryAfter): return .serverBusy(retryAfter: retryAfter ?? defaultRetryAfter)
        case .other(let message): return .failed(.transport(message))
        }
    }
}
