import Foundation
import TelegramCore
import Postbox

public func messageForForwarding(_ message: Message) -> Message {
    return message.activeEphemeralReplacementMessage ?? message
}

public extension Message {
    func isCopyProtected(cachedData: CachedPeerData?) -> Bool {
        return false
    }
}
