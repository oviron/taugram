import Foundation
import TelegramCore

public func userPresenceStringRefreshTimeout(_ presence: TelegramUserPresence, timeDifference: Int32, relativeTo timestamp: Int32) -> Double {
    switch presence.status {
    case let .present(statusTimestamp):

        let statusTimestampInt: Int = Int(statusTimestamp)
        let statusTimestamp = Int32(min(statusTimestampInt, Int(INT32_MAX)))

        if statusTimestamp > INT32_MAX - 1 {
            return Double.infinity
        }
        if statusTimestamp >= timestamp {
            return max(1.0, Double(statusTimestamp - timestamp))
        } else {
            let difference = timestamp - statusTimestamp
            if difference < 30 {
                return Double((30 - difference) + 1)
            } else if difference < 60 * 60 {
                return Double(60 - difference % 60 + 1)
            } else {
                return Double.infinity
            }
        }
    case .recently:
        let activeUntil = Int32(clamping: Int64(presence.lastActivity) - Int64(timeDifference) + 30)
        if activeUntil >= timestamp {
            return Double(activeUntil - timestamp + 1)
        } else if tauObservedLastSeen(presence, timeDifference: TimeInterval(timeDifference), relativeTo: timestamp) != nil { // Taugram
            return userPresenceStringRefreshTimeout(TelegramUserPresence(status: .present(until: presence.lastActivity - timeDifference), lastActivity: 0), timeDifference: timeDifference, relativeTo: timestamp)
        } else {
            return Double.infinity
        }
    case .lastWeek, .lastMonth:
        if tauObservedLastSeen(presence, timeDifference: TimeInterval(timeDifference), relativeTo: timestamp) != nil { // Taugram
            return userPresenceStringRefreshTimeout(TelegramUserPresence(status: .present(until: presence.lastActivity - timeDifference), lastActivity: 0), timeDifference: timeDifference, relativeTo: timestamp)
        }
        return Double.infinity
    case .none:
        return Double.infinity
    }
}

// Taugram
private func tauObservedLastSeenBound(_ status: UserPresenceStatus) -> Int32? {
    switch status {
    case .recently:
        return 3 * 24 * 60 * 60
    case .lastWeek:
        return 7 * 24 * 60 * 60
    case .lastMonth:
        return 31 * 24 * 60 * 60
    case .none, .present:
        return nil
    }
}

public func tauObservedLastSeen(_ presence: TelegramUserPresence, timeDifference: TimeInterval, relativeTo timestamp: Int32) -> Int32? {
    guard TauCoreSettings.shared.tracksHiddenLastSeen, presence.lastActivity > 0, let bound = tauObservedLastSeenBound(presence.status) else {
        return nil
    }
    let observed = Int32(clamping: Int(presence.lastActivity) - Int(timeDifference))
    guard timestamp - observed <= bound else {
        return nil
    }
    return observed
}
